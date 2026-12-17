import 'package:forgejo_toolkit/forgejo_toolkit.dart';
import 'package:test/test.dart';

void main() {
  /// A fake endpoint over [total] items, serving at most [serverMax] per page.
  ({Future<List<int>> Function(int, int) fetch, List<(int, int)> calls}) fake(
    int total, {
    int serverMax = 1000,
  }) {
    final calls = <(int, int)>[];
    return (
      calls: calls,
      fetch: (page, limit) async {
        calls.add((page, limit));
        final size = limit < serverMax ? limit : serverMax;
        final start = (page - 1) * size;
        return [for (var i = start; i < start + size && i < total; i++) i];
      },
    );
  }

  test('streams every item across pages', () async {
    final f = fake(25);
    expect(
      await paginate(f.fetch, limit: 10).toList(),
      List.generate(25, (i) => i),
    );
    expect(f.calls, [(1, 10), (2, 10), (3, 10), (4, 10)]);
  });

  test('stopAtShortPage saves the request for the empty page', () async {
    final f = fake(25);
    await paginate(f.fetch, limit: 10, stopAtShortPage: true).toList();
    expect(f.calls, hasLength(3));
  });

  test('an empty endpoint costs one request', () async {
    final f = fake(0);
    expect(await paginate(f.fetch).toList(), isEmpty);
    expect(f.calls, hasLength(1));
  });

  test('pages through a server with a page size cap', () async {
    final f = fake(120, serverMax: 50);
    expect(await paginate(f.fetch, limit: 50).length, 120);
  });

  test('copes with a limit above the server page size', () async {
    final f = fake(120, serverMax: 50);
    expect(await paginate(f.fetch, limit: 100).length, 120);
  });

  test('stopAtShortPage truncates when limit exceeds the server cap', () async {
    final f = fake(120, serverMax: 50);
    expect(
      await paginate(f.fetch, limit: 100, stopAtShortPage: true).length,
      50,
    );
  });

  test('is lazy: no request until listened, stops when cancelled', () async {
    final f = fake(1000);
    final stream = paginate(f.fetch, limit: 10);
    expect(f.calls, isEmpty);
    expect(await stream.take(5).toList(), [0, 1, 2, 3, 4]);
    expect(f.calls, [(1, 10)]);
  });

  test('propagates errors', () async {
    final stream = paginate<int>(
      (page, limit) async => throw ForgejoException('boom', statusCode: 500),
    );
    await expectLater(stream.toList(), throwsA(isA<ForgejoException>()));
  });

  test('rejects a non-positive limit', () {
    expect(
      paginate<int>((_, _) async => [], limit: 0).toList(),
      throwsArgumentError,
    );
  });
}
