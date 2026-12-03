import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onehit/plugins/agents/agent_session.dart';
import 'package:onehit/plugins/agents/agent_strings.dart';
import 'package:onehit/plugins/agents/t3_source.dart';

void main() {
  test(
    'read-only OAuth, MCP listing and pending questions, expiry and disconnect',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final origin = 'http://127.0.0.1:${server.port}';
      final dir = await Directory.systemTemp.createTemp();
      addTearDown(() async {
        await server.close(force: true);
        await dir.delete(recursive: true);
      });
      final mcp = '$origin/mcp';
      var launches = 0;
      var browserUnavailable = true;
      var ignoreApproval = false;
      var revoked = false;
      var refuse = false;
      var malformed = false;
      var denyQuestions = false;
      var requestIds = ['q1', 'q2'];
      var denyHistory = false;
      var historyReads = 0;
      var revision = '2026-01-01T00:00:00Z';
      String? challenge;
      server.listen((req) async {
        final body = await utf8.decoder.bind(req).join();
        final response = req.response;
        final path = req.uri.path;
        Object? reply;
        switch (path) {
          case '/.well-known/oauth-protected-resource/mcp':
            reply = {
              'resource': mcp,
              'authorization_servers': [origin],
              'scopes_supported': ['orchestration:read'],
            };
          case '/.well-known/oauth-authorization-server':
            reply = {
              'issuer': origin,
              'registration_endpoint': '$origin/reg',
              'authorization_endpoint': '$origin/authorize',
              'token_endpoint': '$origin/token',
              'revocation_endpoint': '$origin/revoke',
            };
          case '/reg':
            final registration = jsonDecode(body) as Map;
            expect(registration['scope'], 'orchestration:read');
            expect(registration['token_endpoint_auth_method'], 'none');
            reply = {'client_id': 'test'};
          case '/token':
            final form = Uri.splitQueryString(body);
            expect(form['resource'], mcp);
            expect(form['code'], 'approved');
            expect(
              base64Url
                  .encode(
                    sha256.convert(utf8.encode(form['code_verifier']!)).bytes,
                  )
                  .replaceAll('=', ''),
              challenge,
            );
            reply = {
              'access_token': 'test-token',
              'expires_in': 2592000,
              'token_type': 'Bearer',
              'scope': 'orchestration:read',
            };
          case '/revoke':
            expect(
              Uri.splitQueryString(body),
              containsPair('token', 'test-token'),
            );
            revoked = true;
          case '/mcp':
            expect(req.headers.value('authorization'), 'Bearer test-token');
            if (refuse) {
              response.statusCode = 401;
              break;
            }
            final rpc = jsonDecode(body) as Map;
            Map? result;
            switch (rpc['method']) {
              case 'initialize':
                response.headers.set('Mcp-Session-Id', 'session');
                result = {
                  'protocolVersion': '2025-06-18',
                  'capabilities': {'tools': {}},
                  'serverInfo': {'name': 'T3 Code', 'version': 'test'},
                };
              case 'notifications/initialized':
              case 'tools/call':
                expect(req.headers.value('Mcp-Session-Id'), 'session');
                if (req.headers.value('MCP-Protocol-Version') != '2025-06-18') {
                  response.statusCode = 400;
                  reply = {
                    'error': {'message': 'Unsupported protocol version'},
                  };
                  break;
                }
                if (rpc['method'] == 'notifications/initialized') {
                  response.statusCode = 202;
                  break;
                }
                final params = rpc['params'] as Map;
                if (params['name'] == 't3_thread_list') {
                  result = {
                    'structuredContent': {
                      'projectId': 'project-test',
                      'currentThreadId': 'abc',
                      'total': 1,
                      'nextCursor': null,
                      if (!malformed)
                        'threads': [
                          {
                            'threadId': 'abc',
                            'title': 'Demo',
                            'status': 'running',
                            'updatedAt': revision,
                          },
                        ],
                    },
                  };
                } else if (params['name'] == 't3_thread_read') {
                  expect(params['arguments'], containsPair('view', 'messages'));
                  expect(params['arguments'], containsPair('threadId', 'abc'));
                  historyReads++;
                  result = denyHistory
                      ? {
                          'isError': true,
                          'content': [
                            {'text': 'capability_denied'},
                          ],
                        }
                      : {
                          'structuredContent': {
                            'items': [
                              {
                                'position': 5,
                                'type': 'assistant_message',
                                'text': '**Ready** to check.',
                              },
                              {
                                'position': 6,
                                'type': 'user_message',
                                'text': 'Do not display',
                              },
                            ],
                          },
                        };
                } else {
                  expect(params['name'], 't3_pending_request');
                  expect(params['arguments'], {
                    'threadId': 'abc',
                    'action': 'list',
                  });
                  result = denyQuestions
                      ? {
                          'isError': true,
                          'content': [
                            {'text': 'Scope forbidden'},
                          ],
                        }
                      : {
                          'structuredContent': {'requestIds': requestIds},
                        };
                }
            }
            if (result != null) reply = {'id': rpc['id'], 'result': result};
        }
        if (reply != null) {
          if (path == '/mcp' && body.contains('t3_thread_list')) {
            response.headers.contentType = ContentType('text', 'event-stream');
            response.write('data: ${jsonEncode(reply)}\n\n');
          } else {
            response.headers.contentType = ContentType.json;
            response.write(jsonEncode(reply));
          }
        }
        await response.close();
      });
      final runtime = File.fromUri(
        dir.uri.resolve('.t3/userdata/server-runtime.json'),
      );
      await runtime.parent.create(recursive: true);
      await runtime.writeAsString(jsonEncode({'origin': origin, 'pid': pid}));
      final source = T3Source(
        dir,
        () => dir,
        processStart: (_) => '1',
        connectTimeout: const Duration(seconds: 1),
        launchBrowser: (url) async {
          launches++;
          if (browserUnavailable) throw const OSError('No default browser');
          if (ignoreApproval) return;
          final query = url.queryParameters;
          expect(query['scope'], 'orchestration:read');
          expect(query['resource'], mcp);
          expect(query['code_challenge_method'], 'S256');
          challenge = query['code_challenge'];
          final callback = Uri.parse(query['redirect_uri']!);
          expect(callback.host, '127.0.0.1');
          expect(callback.port, greaterThan(0));
          final client = HttpClient();
          try {
            for (final (state, issuer, expected) in [
              ('wrong', origin, 400),
              (query['state']!, '$origin/wrong', 400),
              (query['state']!, origin, 200),
            ]) {
              final request = await client.getUrl(
                callback.replace(
                  queryParameters: {
                    'code': 'approved',
                    'state': state,
                    'iss': issuer,
                  },
                ),
              );
              final response = await request.close();
              expect(response.statusCode, expected);
              await response.drain<void>();
            }
          } finally {
            client.close(force: true);
          }
        },
      );
      expect((await source.poll()).issue, SourceIssue.expired);
      source.activate();
      final failed = await source.poll();
      expect(
        sourceNote(failed.issue, 0),
        contains('Could not open the browser'),
      );
      expect((await source.poll()).issue, failed.issue);
      expect(launches, 1);

      await source.disconnect(); // T3 Code switch off.
      browserUnavailable = false;
      ignoreApproval = true;
      source.activate(); // T3 Code switch back on.
      expect((await source.poll()).issue, SourceIssue.auth);
      expect((await source.poll()).issue, SourceIssue.expired);
      expect(launches, 2);

      await source.disconnect();
      ignoreApproval = false;
      source.activate();
      final waiting = (await source.poll()).sessions.single;
      expect(waiting.state, AgentState.waiting);
      expect(waiting.title, 'Demo');
      expect(waiting.conclusion, 'Ready to check.');
      expect(waiting.condition, isNotEmpty);
      requestIds = ['q2', 'q1'];
      final unchanged = (await source.poll()).sessions.single;
      expect(unchanged.conclusion, 'Ready to check.');
      expect(unchanged.condition, waiting.condition);
      expect(historyReads, 1);
      requestIds = ['q2', 'q3'];
      final nextQuestion = (await source.poll()).sessions.single;
      expect(nextQuestion.state, AgentState.waiting);
      expect(nextQuestion.condition, isNot(waiting.condition));
      revision = '2026-01-01T01:00:00Z';
      denyHistory = true;
      final withoutHistory = await source.poll();
      expect(withoutHistory.issue, SourceIssue.t3History);
      expect(withoutHistory.sessions.single.conclusion, isEmpty);
      expect((await source.poll()).sessions.single.title, 'Demo');
      expect(historyReads, 3);
      denyQuestions = true;
      final partial = await source.poll();
      expect(partial.issue, SourceIssue.questions);
      expect(partial.sessions.single.state, AgentState.working);
      final cache = File.fromUri(dir.uri.resolve('t3-token.json'));
      expect(
        jsonDecode(await cache.readAsString()),
        containsPair('access_token', 'test-token'),
      );
      malformed = true;
      expect(
        sourceNote((await source.poll()).issue, 0),
        contains('T3 Code responded in a format OneHit does not understand'),
      );
      refuse = true;
      final refused = await source.poll();
      expect(sourceNote(refused.issue, 0), contains('T3 Code refused access'));
      expect((await source.poll()).issue, refused.issue);
      expect(launches, 3);
      await source.disconnect();
      expect(await cache.exists(), isFalse);
      expect(revoked, isTrue);
      await runtime.delete();
      expect(
        sourceNote((await source.poll()).issue, 0),
        'Could not reach T3 Code.',
      );
    },
  );
}
