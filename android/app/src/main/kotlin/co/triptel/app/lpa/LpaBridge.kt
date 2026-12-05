package co.triptel.app.lpa

import android.util.Log
import co.triptel.app.ccid.ApduChannel
import co.triptel.app.ccid.ApduResult
import co.triptel.app.ccid.CcidTransceiver
import java.security.KeyStore
import java.security.cert.CertificateException
import java.security.cert.CertificateFactory
import java.security.cert.X509Certificate
import java.util.concurrent.atomic.AtomicBoolean
import javax.net.ssl.HttpsURLConnection
import javax.net.ssl.SSLContext
import javax.net.ssl.SSLSocketFactory
import javax.net.ssl.TrustManagerFactory
import javax.net.ssl.X509TrustManager

/**
 * FR-L914: the Kotlin side of the JNI bridge to lpac's `euicc/`
 * (LGPL-2.1-only, vendored unmodified under `third_party/lpac-euicc/`,
 * see its `VENDORED.md`). `lpa_jni.c`'s `struct euicc_apdu_interface`
 * calls back into the five methods below on this exact object (the
 * `jobject thiz` the native entry point was invoked on) -- their
 * names/signatures are load-bearing, not just convention; changing
 * them requires changing `lpa_jni.c`'s cached `jmethodID`s too.
 *
 * Every method here runs the real APDU exchange on
 * [transceiver]'s own worker thread via `executor.submit(...).get()`
 * -- blocking the calling (native) thread until it completes, which
 * is safe because the native entry point ([nativeReadEid]) is itself
 * only ever invoked from a background thread (never the Flutter
 * main-thread MethodChannel handler directly -- see the Dart-facing
 * caller), per `docs/Rules.md`'s "one card, one in-flight APDU
 * exchange at a time."
 */
class LpaBridge(
    private val transceiver: CcidTransceiver,
    /** FR-L917: called from the native download orchestration between
     * each ES9+/ES10b step, on the calling (background) thread --
     * [co.triptel.app.ccid.UsbCcidReaders.downloadProfile] re-posts
     * these to Flutter via an `EventChannel` on the main thread. */
    private val onProgress: ((String) -> Unit)? = null,
) {
    fun connect() {
        // The USB session is already open via UsbCcidReaders.openSession()
        // by the time this bridge exists; nothing further to do.
    }

    fun disconnect() {
        // Session lifetime is owned by UsbCcidReaders, not euicc_fini();
        // nothing to do here either.
    }

    fun logicalChannelOpen(aid: ByteArray): Int = transceiver.executor.submit<Int> {
        val openResult = try {
            transceiver.sendApduOnWorker(0, ApduChannel.buildManageChannelOpen())
        } catch (e: Exception) {
            Log.w(TAG, "logicalChannelOpen: MANAGE CHANNEL open threw", e)
            return@submit -1
        }
        Log.d(TAG, "logicalChannelOpen: openResult=$openResult")
        val channel = (openResult as? ApduResult.Response)
            ?.takeIf { it.isSuccess && it.data.size == 1 }
            ?.data
            ?.get(0)
            ?.toInt()
            ?.and(0xFF)
            ?: return@submit -1
        val selectResult = try {
            transceiver.sendApduOnWorker(channel, ApduChannel.buildSelectByAid(channel, aid))
        } catch (e: Exception) {
            Log.w(TAG, "logicalChannelOpen: SELECT by AID threw", e)
            return@submit -1
        }
        Log.d(TAG, "logicalChannelOpen: channel=$channel selectResult=$selectResult")
        if (selectResult is ApduResult.Response && selectResult.isSuccess) channel else -1
    }.get()

    fun logicalChannelClose(channel: Int) {
        transceiver.executor.submit {
            transceiver.sendApduOnWorker(channel, ApduChannel.buildManageChannelClose(channel))
        }.get()
    }

    /** [tx] already carries the right channel-encoded CLA (`euicc.c`
     * patches it in before calling this) -- [channel] is passed
     * alongside purely so this method's own `transceiveApdu`-driven
     * chaining (FR-L913, `61xx`/`6Cxx`) builds its GET RESPONSE/resend
     * commands against the same channel. The returned bytes include
     * the trailing SW1SW2 (`euicc_apdu_transmit` in `interface.c`
     * slices them off itself), appended here since
     * [CcidTransceiver.sendApduOnWorker] already splits them out. */
    fun transmit(channel: Int, tx: ByteArray): ByteArray = transceiver.executor.submit<ByteArray> {
        // FR-L917: confirmed live -- the card's own write of the final
        // LoadBoundProfilePackage segment took longer than the
        // transceiver's normal 10s default (a real USB CCID reader on
        // the identical card completed the same install fine under a
        // different, longer-timeout LPA client). [CcidTransceiver]'s
        // normal default stays short for every other, fast ES10x probe
        // (Select ISD-R, Read EID, List profiles); only this profile-
        // download transport needs the extra headroom.
        when (val result = transceiver.sendApduOnWorker(channel, tx, timeoutMs = 60_000)) {
            is ApduResult.Response -> {
                result.data + byteArrayOf(result.sw1.toByte(), result.sw2.toByte())
            }
            is ApduResult.Failed -> {
                Log.w(TAG, "transmit ch=$channel txLen=${tx.size} FAILED: ${result.reason}")
                ByteArray(0)
            }
        }
    }.get()

    /** FR-L914's own "done" criterion: a real EID read from a real
     * card, driven entirely through lpac's `euicc_init()` +
     * `es10c_get_eid()` + `euicc_fini()` (native, `lpa_jni.c`) calling
     * back into the methods above. `null` on any failure -- never
     * throws. */
    external fun nativeReadEid(): String?

    /** FR-L915's chip-info summary: SGP.22 spec version + free memory,
     * via lpac's `es10c_ex_get_euiccinfo2()` (native, `lpa_jni.c`),
     * returned as a small JSON string (`{"svn":..,
     * "freeNonVolatileMemory":..,"freeVolatileMemory":..}`). `null` on
     * any failure -- never throws. */
    external fun nativeReadEuiccInfo2(): String?

    /** FR-L916: lists profiles on the card via lpac's
     * `es10c_get_profiles_info()` (native, `lpa_jni.c`), returned as a
     * JSON array string (one object per profile: `iccid`,
     * `serviceProviderName`, `profileName`, `profileNickname`,
     * `state` ("enabled"|"disabled"|"undefined"), `profileClass`
     * ("test"|"provisioning"|"operational"|"undefined")). `null` on
     * any failure -- never throws. */
    external fun nativeListProfiles(): String?

    private var lastHttpStatus = -1

    /** FR-L917: the HTTP side of the ES9+ handshake -- lpac's
     * `euicc/es9p.c` passes a complete `https://...` URL, a
     * NULL-terminated array of request headers, and the JSON request
     * body; expects the response body back (status is read separately
     * via [lastHttpStatusCode], since a plain `ByteArray` return can't
     * also carry a status code across the JNI boundary). `null` on any
     * failure -- never throws back into native code. */
    fun httpTransmit(url: String, headers: Array<String>, body: ByteArray): ByteArray? = try {
        val connection = java.net.URL(url).openConnection() as HttpsURLConnection
        connection.sslSocketFactory = gsmaTrustingSslSocketFactory
        connection.requestMethod = "POST"
        connection.doOutput = true
        connection.connectTimeout = 15_000
        connection.readTimeout = 30_000
        for (header in headers) {
            val colon = header.indexOf(':')
            if (colon > 0) {
                connection.setRequestProperty(
                    header.substring(0, colon).trim(), header.substring(colon + 1).trim())
            }
        }
        connection.outputStream.use { it.write(body) }
        lastHttpStatus = connection.responseCode
        val stream = if (lastHttpStatus in 200..299) connection.inputStream else connection.errorStream
        stream?.use { it.readBytes() } ?: ByteArray(0)
    } catch (e: Exception) {
        Log.w(TAG, "httpTransmit failed", e)
        null
    }

    fun lastHttpStatusCode(): Int = lastHttpStatus

    /** FR-L917: polled by the native download loop between each step,
     * up to and including PrepareDownload (DECISIONS.md: no cancel
     * past that point) -- backed by a single shared flag since this
     * app only ever runs one download at a time (`docs/Rules.md`:
     * "one card, one in-flight APDU exchange at a time"). */
    fun isDownloadCancelRequested(): Boolean = downloadCancelRequested.get()

    fun onDownloadProgress(state: String) {
        onProgress?.invoke(state)
    }

    /** FR-L917: the real SGP.22 ES9+/ES10b download handshake (native,
     * `lpa_jni.c`), driven by [serverAddress] (SM-DP+ hostname),
     * [matchingId] and an optional [confirmationCode]. IMEI is never
     * sent. Returns a JSON string describing the outcome
     * (`{"outcome":"success","iccid":...}` /
     * `{"outcome":"failed","stage":...,"message":...}` /
     * `{"outcome":"cancelled","stage":...}`), or `null` if the call
     * itself couldn't even start. Progress arrives via [onProgress]
     * as the download proceeds. */
    external fun nativeDownloadProfile(
        serverAddress: String, matchingId: String, confirmationCode: String?): String?

    companion object {
        private const val TAG = "LpaBridge"
        private val downloadCancelRequested = AtomicBoolean(false)

        fun resetDownloadCancelFlag() = downloadCancelRequested.set(false)

        fun requestDownloadCancel() = downloadCancelRequested.set(true)

        /**
         * FR-L917: real SM-DP+ servers' ES9+ TLS certificates chain to
         * GSMA's own eSIM-RSP root CA ("GSM Association - RSP2 Root
         * CI1") -- published GSMA PKI infrastructure for remote SIM
         * provisioning, not a general-purpose public web CA, so it
         * isn't in Android's system trust store. Confirmed live: a real
         * download attempt against `rsp-eu.simlessly.com` failed with
         * `CertPathValidatorException: Trust anchor for certification
         * path not found`; this exact certificate was then extracted
         * directly from that server's own real TLS handshake
         * (`openssl s_client -showcerts`), not sourced from any lpac
         * code (AGPL or otherwise) -- it's a public root certificate,
         * not executable logic. Added as an *additional* trust anchor
         * alongside (never instead of) the system's own default CAs,
         * so ordinary HTTPS trust elsewhere in this ES9+ session is
         * unaffected.
         */
        private const val GSMA_RSP2_ROOT_CI1_PEM = """
-----BEGIN CERTIFICATE-----
MIICSTCCAe+gAwIBAgIQbmhWeneg7nyF7hg5Y9+qejAKBggqhkjOPQQDAjBEMRgw
FgYDVQQKEw9HU00gQXNzb2NpYXRpb24xKDAmBgNVBAMTH0dTTSBBc3NvY2lhdGlv
biAtIFJTUDIgUm9vdCBDSTEwIBcNMTcwMjIyMDAwMDAwWhgPMjA1MjAyMjEyMzU5
NTlaMEQxGDAWBgNVBAoTD0dTTSBBc3NvY2lhdGlvbjEoMCYGA1UEAxMfR1NNIEFz
c29jaWF0aW9uIC0gUlNQMiBSb290IENJMTBZMBMGByqGSM49AgEGCCqGSM49AwEH
A0IABJ1qutL0HCMX52GJ6/jeibsAqZfULWj/X10p/Min6seZN+hf5llovbCNuB2n
unLz+O8UD0SUCBUVo8e6n9X1TuajgcAwgb0wDgYDVR0PAQH/BAQDAgEGMA8GA1Ud
EwEB/wQFMAMBAf8wEwYDVR0RBAwwCogIKwYBBAGC6WAwFwYDVR0gAQH/BA0wCzAJ
BgdngRIBAgEAME0GA1UdHwRGMEQwQqBAoD6GPGh0dHA6Ly9nc21hLWNybC5zeW1h
dXRoLmNvbS9vZmZsaW5lY2EvZ3NtYS1yc3AyLXJvb3QtY2kxLmNybDAdBgNVHQ4E
FgQUgTcPUSXQsdQI1MOyMubSXnlb6/swCgYIKoZIzj0EAwIDSAAwRQIgIJdYsOMF
WziPK7l8nh5mu0qiRiVf25oa9ullG/OIASwCIQDqCmDrYf+GziHXBOiwJwnBaeBO
aFsiLzIEOaUuZwdNUw==
-----END CERTIFICATE-----
"""

        /** Trusts the system's default CAs first; only consults the
         * GSMA RSP root as a fallback, so this never widens trust for
         * anything that already validates normally. */
        val gsmaTrustingSslSocketFactory: SSLSocketFactory by lazy {
            val certificateFactory = CertificateFactory.getInstance("X.509")
            val gsmaRoot = certificateFactory.generateCertificate(
                GSMA_RSP2_ROOT_CI1_PEM.byteInputStream()) as X509Certificate

            val defaultTmf =
                TrustManagerFactory.getInstance(TrustManagerFactory.getDefaultAlgorithm())
            defaultTmf.init(null as KeyStore?)
            val defaultTrustManager =
                defaultTmf.trustManagers.filterIsInstance<X509TrustManager>().first()

            val gsmaKeyStore = KeyStore.getInstance(KeyStore.getDefaultType())
            gsmaKeyStore.load(null, null)
            gsmaKeyStore.setCertificateEntry("gsma-rsp2-root-ci1", gsmaRoot)
            val gsmaTmf =
                TrustManagerFactory.getInstance(TrustManagerFactory.getDefaultAlgorithm())
            gsmaTmf.init(gsmaKeyStore)
            val gsmaTrustManager =
                gsmaTmf.trustManagers.filterIsInstance<X509TrustManager>().first()

            val combinedTrustManager = object : X509TrustManager {
                override fun checkClientTrusted(chain: Array<out X509Certificate>, authType: String) {
                    defaultTrustManager.checkClientTrusted(chain, authType)
                }

                override fun checkServerTrusted(chain: Array<out X509Certificate>, authType: String) {
                    try {
                        defaultTrustManager.checkServerTrusted(chain, authType)
                    } catch (e: CertificateException) {
                        gsmaTrustManager.checkServerTrusted(chain, authType)
                    }
                }

                override fun getAcceptedIssuers(): Array<X509Certificate> =
                    defaultTrustManager.acceptedIssuers + gsmaTrustManager.acceptedIssuers
            }

            val sslContext = SSLContext.getInstance("TLS")
            sslContext.init(null, arrayOf(combinedTrustManager), null)
            sslContext.socketFactory
        }

        init {
            System.loadLibrary("triptel-lpa-jni")
        }
    }
}
