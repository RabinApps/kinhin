import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_connection.dart';
import 'package:kinhin_app/client/fake/fake_host_client.dart';
import 'package:kinhin_app/models/task_template.dart';
import 'package:kinhin_app/schema/host_info.dart';
import 'package:kinhin_app/schema/tasks.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

void main() {
  TaskDefinition task(TaskTemplate template, [Map<TemplateField, String> values = const {}]) =>
      template.task({...template.initialValues, ...values}, timeZone: 'Europe/Berlin');

  test('a machine offers the templates that work on it', () async {
    Future<List<TaskTemplate>> on(HostSystem system) async =>
        TaskTemplate.of(await (FakeHostClient(FakeConnection())..system = system).info());
    expect(await on(HostSystem.macos), TaskTemplate.values);
    expect(await on(HostSystem.linux), isNot(contains(TaskTemplate.aiReview)));
    expect(await on(HostSystem.linux), hasLength(TaskTemplate.values.length - 1));
    expect(await on(HostSystem.windows), isEmpty);
  });

  test('every template starts with values that make a sandboxed task with a network of its own', () {
    for (final template in TaskTemplate.values) {
      expect(template.fields.where((field) => !field.accepts(field.initial)), isEmpty, reason: template.name);
      final made = task(template);
      expect(made.runtime, ConfigTaskRuntime.sandboxed, reason: template.name);
      expect(made.network, isNotEmpty, reason: template.name);
      expect(made.name, template.taskName);
    }
  });

  test('the fields refuse what makes no task', () {
    const wrong = {
      TemplateField.repository: [
        '',
        'http://a.b/c',
        'https://',
        'https://a.b/c d',
        r'https://a.b/$(id)',
        'https://a.b/;id',
        'https://a.b/\r\n',
        '::',
      ],
      TemplateField.url: ["https://a.b/'"],
      TemplateField.reportUrl: ['https://a.b/`id`'],
      TemplateField.program: ['git@a.b:c'],
      TemplateField.level: ['low', ''],
      TemplateField.staleDays: ['0', '3651', '-1', '1.5', '0x10', ' 9', '99999999999999999999'],
      TemplateField.warnDays: ['0', '366'],
      TemplateField.status: ['99', '600', 'ok'],
      TemplateField.host: ['', 'a b', 'https://a.b', 'a;b'],
      TemplateField.tokenItem: ['', 'a b', r'$a'],
      TemplateField.programRef: ['', '-x', 'a b'],
      TemplateField.ollama: ['10.0.0.1:11434', '127.0.0.1', 'localhost:0', 'localhost:65536', 'localhost:x'],
      TemplateField.decisionModel: ['a b'],
      TemplateField.reviewModel: [''],
    };
    expect(wrong.keys, unorderedEquals(TemplateField.values));
    for (final MapEntry(key: field, value: values) in wrong.entries) {
      for (final value in values) {
        expect(field.accepts(value), isFalse, reason: '${field.name}: "$value"');
      }
    }
    expect(TemplateField.ollama.accepts('localhost:1'), isTrue);
    expect(TemplateField.level.accepts('critical'), isTrue);
  });

  test('a value is one word of the command, whatever it holds', () {
    final made = task(TaskTemplate.aiReview, {TemplateField.programRef: "it's;id"});
    expect(made.run, contains(r"--branch 'it'\''s;id' https://github.com/RabinApps/kinhin.git kinhin"));
    expect(task(TaskTemplate.repositoryMirror, {TemplateField.repository: ''}).run, contains("--mirror '' mirror.git"));
  });

  test('the network has the hosts of the fields, each once, and none for a broken address', () {
    expect(task(TaskTemplate.dependencyAudit).network, ['github.com', 'registry.npmjs.org']);
    expect(task(TaskTemplate.aiReview).network, ['github.com', 'static.rust-lang.org', '127.0.0.1:11434']);
    expect(task(TaskTemplate.certificateExpiry, {TemplateField.host: 'a.b'}).network, ['a.b']);
    expect(task(TaskTemplate.staleBranches, {TemplateField.repository: '::'}).network, isEmpty);
  });

  test('the values reach the task', () {
    final audit = task(TaskTemplate.dependencyAudit, {TemplateField.level: 'critical'});
    expect(audit.run, contains('--audit-level=critical --json > ../audit.json'));
    expect((audit.schedule! as CronSchedule).timeZone, 'Europe/Berlin');
    expect(task(TaskTemplate.staleBranches, {TemplateField.staleDays: '30'}).env, {'STALE_DAYS': '30'});
    expect(task(TaskTemplate.endpointUptime, {TemplateField.status: '204'}).env, {'EXPECTED_STATUS': '204'});
    expect(task(TaskTemplate.certificateExpiry, {TemplateField.warnDays: '2'}).run, endsWith('-checkend 172800'));
    expect(task(TaskTemplate.certificateExpiry, {TemplateField.warnDays: ''}).run, endsWith('-checkend 1209600'));
    final report = task(TaskTemplate.apiReport, {TemplateField.tokenItem: 'mine'});
    expect(report.secrets['API_TOKEN']!.item, 'mine');
    expect(report.run, isNot(contains('mine')));
    expect(task(TaskTemplate.aiReview).schedule, isNull);
    expect(task(TaskTemplate.aiReview).artifacts, ['decision.json', 'review.md']);
  });
}
