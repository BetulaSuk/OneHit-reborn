import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onehit/config.dart';
import 'package:onehit/item/info_item.dart';
import 'package:onehit/item/item_store.dart';
import 'package:onehit/plugin.dart';
import 'package:onehit/plugin_host.dart';
import 'package:onehit/plugins/agents/agent_session.dart';
import 'package:onehit/plugins/agents/monitor.dart';

class _AgentSource implements AgentSource {
  @override
  String get id => 'claude';
  @override
  Duration get interval => const Duration(seconds: 1);
  AgentSession? current;

  @override
  Future<SourcePoll> poll() async => SourcePoll([?current]);
}

class _Plugin extends OneHitPlugin {
  late PluginHost host;
  int detaches = 0;
  @override
  String get id => 'test';
  @override
  String get name => id;
  @override
  String get description => id;
  @override
  Map<String, IconData> get icons => {'test-glyph': Icons.flag_rounded};
  @override
  Map<String, ImageProvider> get images => {
    'test-glyph': const AssetImage('test.png'),
  };
  @override
  List<PluginSwitch> get switches => [
    PluginSwitch(key: 'watch', label: () => 'Watch'),
  ];
  @override
  void attach(PluginHost host) {
    expect(pluginIcons['test-glyph'], Icons.flag_rounded);
    expect(pluginImages['test-glyph'], const AssetImage('test.png'));
    this.host = host;
  }

  @override
  void detach() => detaches++;
}

PluginNotice notice(
  String sig, {
  String text = 'Waiting',
  bool alert = true,
  String? body,
  bool expand = false,
}) => PluginNotice(
  key: 'x',
  text: text,
  tone: PluginTone.attention,
  sig: sig,
  icon: 'test-glyph',
  alert: alert,
  body: body,
  expand: expand,
);

void main() {
  late ItemStore store;
  late ConfigStore config;
  late PluginHub hub;
  late _Plugin plugin;
  late Directory dir;
  late List<String> spoken;
  late int saves;

  setUp(() {
    saves = 0;
    store = ItemStore([
      InfoItem(id: 'first', text: 'First'),
    ], onSave: (_) => saves++);
    config = ConfigStore(const OneHitConfig(), onSave: (_) {});
    plugin = _Plugin();
    spoken = [];
    dir = Directory.systemTemp.createTempSync('onehit_plugins');
    hub = PluginHub(store, config, dir, [plugin], onAnnounce: spoken.add);
    expect(hub.isEnabled('test'), isFalse);
    hub.setEnabled('test', true);
  });

  tearDown(() {
    hub.dispose();
    store.dispose();
    config.dispose();
    dir.deleteSync(recursive: true);
  });

  test('adds behind the strip, updates and saves in place, then retracts', () {
    plugin.host.show([notice('waiting')]);
    final item = store.all.last;
    expect(store.pinned!.id, 'first');
    expect(item.extra[PluginExtra.plugin], 'test');
    expect(pluginTone(item), PluginTone.attention);
    expect(item.glyph, Icons.flag_rounded);
    expect(store.alerts, [item]);
    expect(spoken, ['Waiting']);
    final before = saves;
    plugin.host.show([notice('waiting', text: 'Updated', alert: false)]);
    expect(store.all.last, same(item));
    expect(item.text, 'Updated');
    expect(store.alerts, isEmpty);
    expect(saves, before + 1);
    expect(spoken, ['Waiting']);
    plugin.host.show([]);
    expect(store.all.single.id, 'first');
    plugin.host.show([notice('waiting')]);
    expect(store.all, hasLength(2));
  });

  test('user delete stays dismissed until the signature changes', () {
    plugin.host.show([notice('waiting', body: 'Original')]);
    store.remove(store.all.last);
    plugin.host.show([notice('waiting', body: 'New conclusion')]);
    expect(spoken, ['Waiting']);
    plugin.host.show([]);
    plugin.host.show([notice('waiting')]);
    expect(store.all, hasLength(1));
    plugin.host.show([notice('error', text: 'Failed')]);
    expect(store.all.last.text, 'Failed');
    expect(spoken, ['Waiting', 'Failed']);
    // Observing a new signature clears the old dismissal even if this
    // new notice is retracted before the original state recurs.
    plugin.host.show([]);
    plugin.host.show([notice('waiting')]);
    expect(store.all, hasLength(2));
  });

  test('a sunk item stays quiet until the signature changes', () {
    plugin.host.show([notice('waiting', body: 'Original')]);
    final item = store.all.last;
    store.setSunk(item, true);
    plugin.host.show([notice('waiting', body: 'Quiet update')]);
    expect(item.sunk, isTrue);
    expect(item.text, 'Waiting\nQuiet update');
    expect(store.alerts, isEmpty);
    expect(spoken, ['Waiting']);
    plugin.host.show([notice('error', text: 'Failed')]);
    expect(item.sunk, isFalse);
    expect(store.alerts, [item]);
    expect(spoken, ['Waiting', 'Failed']);
    store.pin(item);
    expect(store.alerts, isEmpty);
  });

  test('disabling detaches, removes items and ignores old host calls', () {
    final oldHost = plugin.host;
    oldHost.show([notice('waiting')]);
    hub.setEnabled('test', false);
    expect(plugin.detaches, 1);
    expect(pluginIcons['test-glyph'], isNull);
    expect(pluginImages['test-glyph'], isNull);
    expect(store.all, hasLength(1));
    hub.setEnabled('test', true);
    oldHost.show([notice('waiting')]);
    expect(store.all, hasLength(1));
  });

  test('settings default, save, copy and round-trip with unknown values', () {
    expect(hub.switchValue('test', 'watch'), isTrue);
    hub.setSwitch('test', 'watch', false);
    final settings = plugin.host.settings..['private'] = 'keep';
    expect(plugin.host.settings, isNot(contains('private')));
    plugin.host.saveSettings(settings);
    final decoded = OneHitConfig.fromJson(
      config.value.copyWith(language: 'en').toJson(),
    );
    expect(decoded.plugins['test'], {
      'enabled': true,
      'watch': false,
      'private': 'keep',
    });
    expect(OneHitConfig.fromJson({'plugins': 'bad'}).plugins, isEmpty);
    expect(
      OneHitConfig.fromJson({
        'plugins': {'test': 'bad'},
      }).plugins,
      isEmpty,
    );
    expect(plugin.host.dataDir.existsSync(), isTrue);
    expect(
      plugin.host.dataDir.path,
      endsWith('plugins${Platform.pathSeparator}test'),
    );
  });

  test('body is stored but not read aloud; expand applies only on add', () {
    plugin.host.show([notice('waiting', body: 'Starting', expand: true)]);
    final item = store.all.last;
    expect(item.text, 'Waiting\nStarting');
    expect(item.detail, isTrue);
    store.setDetail(item, false);
    plugin.host.show([notice('waiting', body: 'More details', expand: true)]);
    expect(item.text, 'Waiting\nMore details');
    expect(item.detail, isFalse);
    expect(spoken, ['Waiting']);
    plugin.host.show([notice('done', text: 'Done', expand: true)]);
    expect(item.text, 'Done');
    expect(item.detail, isFalse);
    expect(spoken, ['Waiting', 'Done']);
  });

  testWidgets('agent state and body changes reach the real item store', (
    tester,
  ) async {
    final source = _AgentSource();
    late final AgentMonitor live;
    live = AgentMonitor(
      [source],
      onChange: () {
        plugin.host.show(live.notices((_) => true));
      },
    );
    addTearDown(live.dispose);
    live.configure({'claude'});

    Future<void> poll(
      AgentState? state, {
      String question = '',
      String reply = '',
    }) async {
      source.current = state == null
          ? null
          : AgentSession(
              source: 'claude',
              id: 'native',
              agent: 'claude',
              title: 'Project',
              state: state,
              detail: question,
              conclusion: reply,
            );
      await tester.pump(const Duration(seconds: 1));
    }

    await poll(AgentState.working);
    expect(store.alerts, isEmpty);
    await poll(AgentState.waiting, question: 'Approve draft?');
    final waiting = store.alerts.single;
    expect(pluginTone(waiting), PluginTone.attention);
    expect(waiting.text, endsWith('\nApprove draft?'));
    store.setSunk(waiting, true);
    await poll(AgentState.waiting, question: 'Approve plan?');
    expect(store.alerts.single, same(waiting));
    expect(waiting.text, endsWith('\nApprove plan?'));
    expect(pluginTone(waiting), PluginTone.attention);
    expect(spoken, hasLength(2));
    store.remove(waiting);
    await poll(AgentState.working);
    expect(store.all, hasLength(1));
    await poll(AgentState.waiting, question: 'Approve plan?');
    expect(store.alerts.single.text, endsWith('\nApprove plan?'));
    expect(pluginTone(store.alerts.single), PluginTone.attention);
    await poll(AgentState.working);
    expect(store.all, hasLength(1));
    await poll(AgentState.idle, reply: 'First reply');
    final done = store.alerts.single;
    expect(pluginTone(done), PluginTone.done);
    expect(done.text, endsWith('\nFirst reply'));
    var notifications = 0;
    store.addListener(() => notifications++);
    store.setSunk(done, true);
    final before = (notifications, spoken.length, saves);
    await poll(AgentState.idle, reply: 'Updated reply');
    expect(store.all.last, same(done));
    expect(done.text, endsWith('\nUpdated reply'));
    expect(pluginTone(done), PluginTone.done);
    expect(done.sunk, isTrue);
    expect(
      (notifications, spoken.length, saves),
      (before.$1 + 1, before.$2, before.$3 + 1),
    );
    store.remove(done);
    await poll(AgentState.working);
    expect(store.all, hasLength(1));
    await poll(AgentState.idle, reply: 'Second turn');
    expect(store.alerts.single.text, endsWith('\nSecond turn'));
    expect(pluginTone(store.alerts.single), PluginTone.done);
    await poll(null);
    expect(store.all, hasLength(1));
    live.dispose();
  });

  test('a floating item that changes state is announced again', () {
    plugin.host.show([notice('waiting')]);
    plugin.host.show([notice('waiting', text: 'Same state, new title')]);
    expect(spoken, ['Waiting']);
    plugin.host.show([notice('error', text: 'Failed')]);
    expect(spoken, ['Waiting', 'Failed']);
    expect(store.alerts.single.text, 'Failed');
  });
}
