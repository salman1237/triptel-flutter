import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/features/support/application/support_topics.dart';

void main() {
  const all = SupportTopic.values;

  test('empty or blank query keeps every topic in order', () {
    expect(filterSupportTopics('', all), all);
    expect(filterSupportTopics('   ', all), all);
  });

  test('matches labels and keywords, case-insensitively', () {
    expect(filterSupportTopics('INSTALL', all), [SupportTopic.install]);
    expect(filterSupportTopics('whatsapp', all), [SupportTopic.contact]);
    expect(filterSupportTopics('usage', all), [SupportTopic.checkData]);
  });

  test('every word must match', () {
    expect(filterSupportTopics('install whatsapp', all), isEmpty);
    expect(filterSupportTopics('esim install', all), [SupportTopic.install]);
  });
}
