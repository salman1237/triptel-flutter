/*
 * FR-L914: this app's own JNI glue -- implements lpac's
 * `struct euicc_apdu_interface` (euicc/interface.h, LGPL-2.1-only,
 * vendored unmodified under third_party/lpac-euicc/) by calling back
 * up into the Kotlin `co.triptel.app.lpa.LpaBridge` class, which
 * itself drives the already device-verified `CcidTransceiver`/
 * `ApduChannel` (FR-L912/FR-L913). This file is Triptel's own code,
 * not vendored -- see third_party/lpac-euicc/VENDORED.md.
 *
 * Design confirmed against two independent sources before writing a
 * byte of glue code (the FR's own required "interface spike" step):
 *  - euicc/interface.h and euicc/euicc.c (this repo's own vendored
 *    copy) for the real struct shape and what euicc_init()/
 *    euicc_apdu_transmit() actually expect from each callback.
 *  - gitea.angry.im/jmp-sim/jmp-sim-manager's
 *    libs/lpac-jni/src/main/jni/lpac-jni/interface-wrapper.c, a real
 *    shipping JNI bridge to the same euicc/interface.h, independently
 *    confirming the same method shapes (logicalChannelOpen(aid): Int,
 *    logicalChannelClose(channel), transmit(channel, tx): ByteArray).
 */

#include <jni.h>
#include <stdlib.h>
#include <string.h>

#include <cjson-ext/cJSON_ex.h>
#include <cjson/cJSON.h>
#include <euicc/es10b.h>
#include <euicc/es10c.h>
#include <euicc/es10c_ex.h>
#include <euicc/es9p.h>
#include <euicc/euicc.h>

static JavaVM *g_vm = NULL;
static jclass g_bridge_class = NULL;
static jmethodID g_method_connect = NULL;
static jmethodID g_method_disconnect = NULL;
static jmethodID g_method_logical_channel_open = NULL;
static jmethodID g_method_logical_channel_close = NULL;
static jmethodID g_method_transmit = NULL;
/* FR-L917: the HTTP side of the ES9+ handshake (SM-DP+ over HTTPS) --
 * same "call back into Kotlin, which does the real I/O" pattern as the
 * APDU methods above. */
static jmethodID g_method_http_transmit = NULL;
static jmethodID g_method_last_http_status = NULL;
static jmethodID g_method_is_cancel_requested = NULL;
static jmethodID g_method_on_download_progress = NULL;

/* lpac calls back on whatever thread called euicc_init()/es10x
 * commands; that thread already attached to the JVM (it's the one
 * that invoked our own native entry point), so plain GetEnv is enough
 * -- no AttachCurrentThread dance needed here. */
static JNIEnv *get_env(void) {
    JNIEnv *env = NULL;
    (*g_vm)->GetEnv(g_vm, (void **)&env, JNI_VERSION_1_6);
    return env;
}

static void cache_methods_if_needed(JNIEnv *env, jobject bridge) {
    if (g_bridge_class != NULL) return;
    jclass local_class = (*env)->GetObjectClass(env, bridge);
    g_bridge_class = (*env)->NewGlobalRef(env, local_class);
    g_method_connect = (*env)->GetMethodID(env, g_bridge_class, "connect", "()V");
    g_method_disconnect = (*env)->GetMethodID(env, g_bridge_class, "disconnect", "()V");
    g_method_logical_channel_open =
        (*env)->GetMethodID(env, g_bridge_class, "logicalChannelOpen", "([B)I");
    g_method_logical_channel_close =
        (*env)->GetMethodID(env, g_bridge_class, "logicalChannelClose", "(I)V");
    g_method_transmit =
        (*env)->GetMethodID(env, g_bridge_class, "transmit", "(I[B)[B");
    g_method_http_transmit = (*env)->GetMethodID(
        env, g_bridge_class, "httpTransmit", "(Ljava/lang/String;[Ljava/lang/String;[B)[B");
    g_method_last_http_status =
        (*env)->GetMethodID(env, g_bridge_class, "lastHttpStatusCode", "()I");
    g_method_is_cancel_requested =
        (*env)->GetMethodID(env, g_bridge_class, "isDownloadCancelRequested", "()Z");
    g_method_on_download_progress = (*env)->GetMethodID(
        env, g_bridge_class, "onDownloadProgress", "(Ljava/lang/String;)V");
}

/* The one open session at a time this app supports (docs/Rules.md:
 * "one card, one in-flight APDU exchange at a time"). */
static jobject g_bridge = NULL;
static int g_current_channel = 0;

static int apdu_connect(struct euicc_ctx *ctx) {
    (void)ctx;
    JNIEnv *env = get_env();
    (*env)->CallVoidMethod(env, g_bridge, g_method_connect);
    if ((*env)->ExceptionCheck(env)) {
        (*env)->ExceptionClear(env);
        return -1;
    }
    return 0;
}

static void apdu_disconnect(struct euicc_ctx *ctx) {
    (void)ctx;
    JNIEnv *env = get_env();
    (*env)->CallVoidMethod(env, g_bridge, g_method_disconnect);
    (*env)->ExceptionClear(env);
}

static int apdu_logic_channel_open(struct euicc_ctx *ctx, const uint8_t *aid, uint8_t aid_len) {
    (void)ctx;
    JNIEnv *env = get_env();
    jbyteArray aid_arr = (*env)->NewByteArray(env, aid_len);
    (*env)->SetByteArrayRegion(env, aid_arr, 0, aid_len, (const jbyte *)aid);
    jint channel = (*env)->CallIntMethod(env, g_bridge, g_method_logical_channel_open, aid_arr);
    (*env)->DeleteLocalRef(env, aid_arr);
    if ((*env)->ExceptionCheck(env)) {
        (*env)->ExceptionClear(env);
        return -1;
    }
    g_current_channel = channel;
    return channel;
}

static void apdu_logic_channel_close(struct euicc_ctx *ctx, uint8_t channel) {
    (void)ctx;
    JNIEnv *env = get_env();
    (*env)->CallVoidMethod(env, g_bridge, g_method_logical_channel_close, (jint)channel);
    (*env)->ExceptionClear(env);
}

static int apdu_transmit(struct euicc_ctx *ctx, uint8_t **rx, uint32_t *rx_len, const uint8_t *tx,
                         uint32_t tx_len) {
    (void)ctx;
    JNIEnv *env = get_env();
    jbyteArray tx_arr = (*env)->NewByteArray(env, (jsize)tx_len);
    (*env)->SetByteArrayRegion(env, tx_arr, 0, (jsize)tx_len, (const jbyte *)tx);
    jbyteArray rx_arr = (jbyteArray)(*env)->CallObjectMethod(
        env, g_bridge, g_method_transmit, (jint)g_current_channel, tx_arr);
    (*env)->DeleteLocalRef(env, tx_arr);
    if ((*env)->ExceptionCheck(env) || rx_arr == NULL) {
        (*env)->ExceptionClear(env);
        return -1;
    }
    jsize len = (*env)->GetArrayLength(env, rx_arr);
    if (len < 2) {
        /* Not even room for SW1SW2 -- euicc_apdu_transmit (interface.c)
         * requires at least 2 bytes; let it reject this explicitly
         * rather than returning a buffer it would misparse. */
        (*env)->DeleteLocalRef(env, rx_arr);
        *rx = NULL;
        *rx_len = 0;
        return 0;
    }
    *rx = (uint8_t *)calloc((size_t)len, 1);
    (*env)->GetByteArrayRegion(env, rx_arr, 0, len, (jbyte *)*rx);
    *rx_len = (uint32_t)len;
    (*env)->DeleteLocalRef(env, rx_arr);
    return 0;
}

static struct euicc_apdu_interface g_apdu_interface = {
    .connect = &apdu_connect,
    .disconnect = &apdu_disconnect,
    .logic_channel_open = &apdu_logic_channel_open,
    .logic_channel_close = &apdu_logic_channel_close,
    .transmit = &apdu_transmit,
    .userdata = NULL,
};

/*
 * FR-L917: the ES9+ side talks HTTPS to the SM-DP+, not the card --
 * `es9p_trans_ex` (euicc/es9p.c) passes a complete `https://...` URL,
 * a NULL-terminated request-header array, and the JSON request body;
 * expects back an HTTP status code and the response body. The real
 * socket/TLS work happens in Kotlin (`LpaBridge.httpTransmit`), same
 * "native glue calls back into already-verified Kotlin" shape as the
 * APDU interface above -- just over the network instead of USB.
 */
static int http_transmit(struct euicc_ctx *ctx, const char *url, uint32_t *rcode, uint8_t **rx, uint32_t *rx_len,
                         const uint8_t *tx, uint32_t tx_len, const char **headers) {
    (void)ctx;
    JNIEnv *env = get_env();

    int header_count = 0;
    while (headers != NULL && headers[header_count] != NULL) header_count++;
    jclass string_class = (*env)->FindClass(env, "java/lang/String");
    jobjectArray headers_arr = (*env)->NewObjectArray(env, header_count, string_class, NULL);
    for (int i = 0; i < header_count; i++) {
        jstring h = (*env)->NewStringUTF(env, headers[i]);
        (*env)->SetObjectArrayElement(env, headers_arr, i, h);
        (*env)->DeleteLocalRef(env, h);
    }
    (*env)->DeleteLocalRef(env, string_class);

    jstring url_str = (*env)->NewStringUTF(env, url);
    jbyteArray tx_arr = (*env)->NewByteArray(env, (jsize)tx_len);
    (*env)->SetByteArrayRegion(env, tx_arr, 0, (jsize)tx_len, (const jbyte *)tx);

    jbyteArray rx_arr = (jbyteArray)(*env)->CallObjectMethod(
        env, g_bridge, g_method_http_transmit, url_str, headers_arr, tx_arr);

    (*env)->DeleteLocalRef(env, url_str);
    (*env)->DeleteLocalRef(env, headers_arr);
    (*env)->DeleteLocalRef(env, tx_arr);

    if ((*env)->ExceptionCheck(env) || rx_arr == NULL) {
        (*env)->ExceptionClear(env);
        return -1;
    }

    jint status = (*env)->CallIntMethod(env, g_bridge, g_method_last_http_status);
    (*env)->ExceptionClear(env);
    *rcode = (uint32_t)status;

    jsize len = (*env)->GetArrayLength(env, rx_arr);
    *rx = (uint8_t *)calloc(len > 0 ? (size_t)len : 1, 1);
    if (len > 0) (*env)->GetByteArrayRegion(env, rx_arr, 0, len, (jbyte *)*rx);
    *rx_len = (uint32_t)len;
    (*env)->DeleteLocalRef(env, rx_arr);
    return 0;
}

static struct euicc_http_interface g_http_interface = {
    .transmit = &http_transmit,
    .userdata = NULL,
};

static void report_progress(JNIEnv *env, const char *state) {
    jstring s = (*env)->NewStringUTF(env, state);
    (*env)->CallVoidMethod(env, g_bridge, g_method_on_download_progress, s);
    (*env)->ExceptionClear(env);
    (*env)->DeleteLocalRef(env, s);
}

static int is_cancel_requested(JNIEnv *env) {
    jboolean v = (*env)->CallBooleanMethod(env, g_bridge, g_method_is_cancel_requested);
    (*env)->ExceptionClear(env);
    return v == JNI_TRUE;
}

/* SGP.22 wants a cancelled session actively reported to the SM-DP+,
 * not just silently abandoned client-side -- but only once a real HTTP
 * transaction exists to cancel (i.e. past InitiateAuthentication).
 * Best-effort: a failure here doesn't change the "cancelled" outcome
 * already decided by the caller. */
static void cancel_session_if_in_progress(struct euicc_ctx *ctx) {
    if (ctx->http._internal.transaction_id_http == NULL) return;
    if (es10b_cancel_session(ctx, ES10B_CANCEL_SESSION_REASON_ENDUSERREJECTION) == 0
        && ctx->http._internal.b64_cancel_session_response != NULL) {
        es9p_cancel_session(ctx);
    }
}

static cJSON *build_outcome_json(const char *outcome, const char *stage) {
    cJSON *json = cJSON_CreateObject();
    cJSON_AddStringToObject(json, "outcome", outcome);
    cJSON_AddStringOrNullToObject(json, "stage", stage);
    return json;
}

static cJSON *build_failure_json(const char *stage, const char *reasonCode, const char *subjectCode,
                                  const char *subjectIdentifier, const char *message) {
    cJSON *json = build_outcome_json("failed", stage);
    cJSON_AddStringOrNullToObject(json, "reasonCode", reasonCode);
    cJSON_AddStringOrNullToObject(json, "subjectCode", subjectCode);
    cJSON_AddStringOrNullToObject(json, "subjectIdentifier", subjectIdentifier);
    cJSON_AddStringOrNullToObject(json, "message", message);
    return json;
}

/*
 * FR-L917: the real SGP.22 ES9+/ES10b download handshake, orchestrated
 * here (this is Triptel's own glue, not vendored -- lpac's own CLI
 * orchestration of these same calls lives in its AGPL `src/`, never
 * read or copied; this sequence is public SGP.22 protocol knowledge,
 * independently confirmed against this repo's own vendored LGPL
 * `euicc/es9p.h`/`es10b.h` function contracts):
 *   ES10b.GetEUICCChallenge+Info1 -> ES9+.InitiateAuthentication ->
 *   ES10b.AuthenticateServer -> ES9+.AuthenticateClient ->
 *   ES10b.PrepareDownload [point of no return] ->
 *   ES9+.GetBoundProfilePackage -> ES10b.LoadBoundProfilePackage ->
 *   (best-effort) ES9+.HandleNotification for the install event.
 * Cancel is only honored up to and including PrepareDownload
 * (DECISIONS.md) -- once the SM-DP+ has generated a profile package
 * bound to this eUICC/transaction, aborting client-side can't undo
 * that, so cancellation after this point isn't offered to the user
 * (`isDownloadCancelRequested()` is simply never polled again).
 * IMEI is never sent (FR's own requirement) -- NULL every time.
 */
JNIEXPORT jstring JNICALL Java_co_triptel_app_lpa_LpaBridge_nativeDownloadProfile(
    JNIEnv *env, jobject thiz, jstring serverAddress, jstring matchingId, jstring confirmationCode) {
    cache_methods_if_needed(env, thiz);
    g_bridge = (*env)->NewGlobalRef(env, thiz);

    const char *server_address_c = (*env)->GetStringUTFChars(env, serverAddress, NULL);
    const char *matching_id_c = (*env)->GetStringUTFChars(env, matchingId, NULL);
    const char *confirmation_code_c =
        confirmationCode != NULL ? (*env)->GetStringUTFChars(env, confirmationCode, NULL) : NULL;
    char *server_address_owned = strdup(server_address_c);

    struct euicc_ctx ctx;
    memset(&ctx, 0, sizeof(ctx));
    ctx.apdu.interface = &g_apdu_interface;
    ctx.http.interface = &g_http_interface;
    ctx.http.server_address = server_address_owned;

    cJSON *result_json = NULL;
    int initialized = 0;

    if (euicc_init(&ctx) != 0) {
        result_json = build_failure_json("connecting", NULL, NULL, NULL, "Couldn't open a session with the card.");
        goto done;
    }
    initialized = 1;

    if (is_cancel_requested(env)) {
        result_json = build_outcome_json("cancelled", "connecting");
        goto fini;
    }
    report_progress(env, "gettingChallenge");
    if (es10b_get_euicc_challenge_and_info(&ctx) != 0) {
        result_json = build_failure_json("gettingChallenge", NULL, NULL, NULL, "Couldn't read the card's challenge.");
        goto fini;
    }

    if (is_cancel_requested(env)) {
        cancel_session_if_in_progress(&ctx);
        result_json = build_outcome_json("cancelled", "gettingChallenge");
        goto fini;
    }
    report_progress(env, "initiatingAuthentication");
    if (es9p_initiate_authentication(&ctx) != 0) {
        result_json = build_failure_json("initiatingAuthentication", ctx.http.status.reasonCode,
                                          ctx.http.status.subjectCode, ctx.http.status.subjectIdentifier,
                                          ctx.http.status.message);
        goto fini;
    }

    if (is_cancel_requested(env)) {
        cancel_session_if_in_progress(&ctx);
        result_json = build_outcome_json("cancelled", "initiatingAuthentication");
        goto fini;
    }
    report_progress(env, "authenticatingServer");
    if (es10b_authenticate_server(&ctx, matching_id_c, NULL) != 0) {
        result_json = build_failure_json("authenticatingServer", NULL, NULL, NULL,
                                          "The card rejected the SM-DP+ server's certificate.");
        goto fini;
    }

    if (is_cancel_requested(env)) {
        cancel_session_if_in_progress(&ctx);
        result_json = build_outcome_json("cancelled", "authenticatingServer");
        goto fini;
    }
    report_progress(env, "authenticatingClient");
    if (es9p_authenticate_client(&ctx) != 0) {
        result_json = build_failure_json("authenticatingClient", ctx.http.status.reasonCode,
                                          ctx.http.status.subjectCode, ctx.http.status.subjectIdentifier,
                                          ctx.http.status.message);
        goto fini;
    }

    if (is_cancel_requested(env)) {
        cancel_session_if_in_progress(&ctx);
        result_json = build_outcome_json("cancelled", "authenticatingClient");
        goto fini;
    }
    report_progress(env, "preparingDownload");
    if (es10b_prepare_download(&ctx, confirmation_code_c) != 0) {
        result_json = build_failure_json("preparingDownload", NULL, NULL, NULL,
                                          "The card rejected the download (wrong confirmation code?).");
        goto fini;
    }

    /* Last chance to cancel -- the SM-DP+ hasn't generated the bound
     * profile package yet. */
    if (is_cancel_requested(env)) {
        cancel_session_if_in_progress(&ctx);
        result_json = build_outcome_json("cancelled", "preparingDownload");
        goto fini;
    }
    report_progress(env, "downloadingProfile");
    if (es9p_get_bound_profile_package(&ctx) != 0) {
        result_json = build_failure_json("downloadingProfile", ctx.http.status.reasonCode,
                                          ctx.http.status.subjectCode, ctx.http.status.subjectIdentifier,
                                          ctx.http.status.message);
        goto fini;
    }

    report_progress(env, "installingProfile");
    struct es10b_load_bound_profile_package_result install_result;
    memset(&install_result, 0, sizeof(install_result));
    if (es10b_load_bound_profile_package(&ctx, &install_result) != 0) {
        /* `bppCommandId` names which of the (potentially several)
         * BPP segments (InitialiseSecureChannel/ConfigureISDP/
         * StoreMetadata(2)/ReplaceSessionKeys/LoadProfileElements)
         * was in flight when this failed -- distinct from
         * `errorReason`, and still meaningful even when errorReason
         * itself is UNDEFINED (e.g. a transport-level failure on one
         * of the segmented ES10x exchanges, as opposed to the card
         * explicitly reporting an ErrorResult). Surfaced so a failure
         * here is diagnosable without guessing. */
        char reason_str[8];
        snprintf(reason_str, sizeof(reason_str), "%d", (int)install_result.errorReason);
        char command_id_str[8];
        snprintf(command_id_str, sizeof(command_id_str), "%d", (int)install_result.bppCommandId);
        result_json = build_failure_json("installingProfile", NULL, command_id_str, reason_str,
                                          "The card rejected the profile.");
        free(install_result.iccid);
        goto fini;
    }

    result_json = build_outcome_json("success", NULL);
    cJSON_AddStringOrNullToObject(result_json, "iccid", install_result.iccid);
    free(install_result.iccid);
    install_result.iccid = NULL;

    report_progress(env, "sendingNotification");
    /* Best-effort per docs/Rules.md ("send them after download ... or
     * queue them visibly, never drop them silently") -- a dedicated
     * notification inbox is FR-L921's job; this just tries to clear
     * the one this install just created so the common case doesn't
     * need FR-L921 to be correct. A failure here never changes the
     * already-decided "success" outcome -- the notification simply
     * stays pending on the card for FR-L921 to find later. */
    struct es10b_notification_metadata_list *notifications = NULL;
    if (es10b_list_notification(&ctx, &notifications) == 0) {
        for (struct es10b_notification_metadata_list *n = notifications; n != NULL; n = n->next) {
            if (n->iccid != NULL && install_result.iccid != NULL && strcmp(n->iccid, install_result.iccid) == 0) {
                struct es10b_pending_notification pending;
                memset(&pending, 0, sizeof(pending));
                if (es10b_retrieve_notifications_list(&ctx, &pending, n->seqNumber) == 0) {
                    if (es9p_handle_notification(&ctx, pending.b64_PendingNotification) == 0) {
                        es10b_remove_notification_from_list(&ctx, n->seqNumber);
                    }
                    es10b_pending_notification_free(&pending);
                }
                break;
            }
        }
        es10b_notification_metadata_list_free_all(notifications);
    }

fini:
    if (initialized) {
        euicc_http_cleanup(&ctx);
        euicc_fini(&ctx);
    }
done:
    free(server_address_owned);
    (*env)->ReleaseStringUTFChars(env, serverAddress, server_address_c);
    (*env)->ReleaseStringUTFChars(env, matchingId, matching_id_c);
    if (confirmationCode != NULL) (*env)->ReleaseStringUTFChars(env, confirmationCode, confirmation_code_c);

    char *printed = cJSON_PrintUnformatted(result_json);
    jstring result = printed != NULL ? (*env)->NewStringUTF(env, printed) : NULL;
    if (printed != NULL) free(printed);
    cJSON_Delete(result_json);

    (*env)->DeleteGlobalRef(env, g_bridge);
    g_bridge = NULL;
    return result;
}

JNIEXPORT jint JNICALL JNI_OnLoad(JavaVM *vm, void *reserved) {
    (void)reserved;
    g_vm = vm;
    return JNI_VERSION_1_6;
}

/*
 * FR-L914 spike: the done-criterion the FR itself names -- "a real
 * EID read from a real card." Builds a euicc_ctx backed by this
 * file's apdu_interface (which calls back into [bridge]), runs
 * euicc_init() (MANAGE CHANNEL open + SELECT ISD-R, per euicc.c) then
 * es10c_get_eid(), then euicc_fini(). Returns the real EID string, or
 * NULL on any failure (never throws back to Kotlin).
 */
JNIEXPORT jstring JNICALL Java_co_triptel_app_lpa_LpaBridge_nativeReadEid(JNIEnv *env, jobject thiz) {
    cache_methods_if_needed(env, thiz);
    g_bridge = (*env)->NewGlobalRef(env, thiz);

    struct euicc_ctx ctx;
    memset(&ctx, 0, sizeof(ctx));
    ctx.apdu.interface = &g_apdu_interface;

    jstring result = NULL;
    if (euicc_init(&ctx) == 0) {
        char *eid = NULL;
        if (es10c_get_eid(&ctx, &eid) == 0 && eid != NULL) {
            result = (*env)->NewStringUTF(env, eid);
            free(eid);
        }
        euicc_fini(&ctx);
    }

    (*env)->DeleteGlobalRef(env, g_bridge);
    g_bridge = NULL;
    return result;
}

/*
 * FR-L915: the chip-info summary the FR asks for (free memory, SGP.22
 * version) -- SGP.22's `svn` field (es10c_ex_euiccinfo2.svn) *is* the
 * spec version number, per euicc/es10c_ex.c's own comment on tag 0x82.
 * Returned as a small JSON string (cJSON is already linked in via
 * lpac-cjson, see Android.mk) rather than inventing a second ad-hoc
 * serialization just for this one call; Kotlin/Dart parse it.
 * NULL on any failure (device unplugged mid-read included -- the
 * caller distinguishes that from other failures by re-checking
 * UsbManager.deviceList, not from anything this function reports).
 */
JNIEXPORT jstring JNICALL Java_co_triptel_app_lpa_LpaBridge_nativeReadEuiccInfo2(JNIEnv *env, jobject thiz) {
    cache_methods_if_needed(env, thiz);
    g_bridge = (*env)->NewGlobalRef(env, thiz);

    struct euicc_ctx ctx;
    memset(&ctx, 0, sizeof(ctx));
    ctx.apdu.interface = &g_apdu_interface;

    jstring result = NULL;
    if (euicc_init(&ctx) == 0) {
        struct es10c_ex_euiccinfo2 info;
        if (es10c_ex_get_euiccinfo2(&ctx, &info) == 0) {
            cJSON *json = cJSON_CreateObject();
            cJSON_AddStringOrNullToObject(json, "svn", info.svn);
            cJSON_AddNumberToObject(json, "freeNonVolatileMemory",
                                     info.extCardResource.freeNonVolatileMemory);
            cJSON_AddNumberToObject(json, "freeVolatileMemory",
                                     info.extCardResource.freeVolatileMemory);
            char *printed = cJSON_PrintUnformatted(json);
            if (printed != NULL) {
                result = (*env)->NewStringUTF(env, printed);
                free(printed);
            }
            cJSON_Delete(json);
            es10c_ex_euiccinfo2_free(&info);
        }
        euicc_fini(&ctx);
    }

    (*env)->DeleteGlobalRef(env, g_bridge);
    g_bridge = NULL;
    return result;
}

static const char *profile_state_str(enum es10c_profile_state state) {
    switch (state) {
        case ES10C_PROFILE_STATE_DISABLED: return "disabled";
        case ES10C_PROFILE_STATE_ENABLED: return "enabled";
        default: return "undefined";
    }
}

static const char *profile_class_str(enum es10c_profile_class cls) {
    switch (cls) {
        case ES10C_PROFILE_CLASS_TEST: return "test";
        case ES10C_PROFILE_CLASS_PROVISIONING: return "provisioning";
        case ES10C_PROFILE_CLASS_OPERATIONAL: return "operational";
        default: return "undefined";
    }
}

/*
 * FR-L916: list profiles on the card via es10c_get_profiles_info()'s
 * linked list, walked into a JSON array (same JSON-string JNI
 * convention as FR-L915's nativeReadEuiccInfo2, DECISIONS.md
 * 2026-11-22). Only the fields this FR asks for are surfaced: ICCID
 * (raw -- masking is the Dart UI's job, same as the EID), provider
 * (serviceProviderName), profile name/nickname, enabled/disabled
 * state, and profile class. NULL on any failure, never throws.
 */
JNIEXPORT jstring JNICALL Java_co_triptel_app_lpa_LpaBridge_nativeListProfiles(JNIEnv *env, jobject thiz) {
    cache_methods_if_needed(env, thiz);
    g_bridge = (*env)->NewGlobalRef(env, thiz);

    struct euicc_ctx ctx;
    memset(&ctx, 0, sizeof(ctx));
    ctx.apdu.interface = &g_apdu_interface;

    jstring result = NULL;
    if (euicc_init(&ctx) == 0) {
        struct es10c_profile_info_list *list = NULL;
        if (es10c_get_profiles_info(&ctx, &list) == 0) {
            cJSON *array = cJSON_CreateArray();
            for (struct es10c_profile_info_list *p = list; p != NULL; p = p->next) {
                cJSON *item = cJSON_CreateObject();
                cJSON_AddStringOrNullToObject(item, "iccid", p->iccid);
                cJSON_AddStringOrNullToObject(item, "serviceProviderName", p->serviceProviderName);
                cJSON_AddStringOrNullToObject(item, "profileName", p->profileName);
                cJSON_AddStringOrNullToObject(item, "profileNickname", p->profileNickname);
                cJSON_AddStringToObject(item, "state", profile_state_str(p->profileState));
                cJSON_AddStringToObject(item, "profileClass", profile_class_str(p->profileClass));
                cJSON_AddItemToArray(array, item);
            }
            char *printed = cJSON_PrintUnformatted(array);
            if (printed != NULL) {
                result = (*env)->NewStringUTF(env, printed);
                free(printed);
            }
            cJSON_Delete(array);
            es10c_profile_info_list_free_all(list);
        }
        euicc_fini(&ctx);
    }

    (*env)->DeleteGlobalRef(env, g_bridge);
    g_bridge = NULL;
    return result;
}
