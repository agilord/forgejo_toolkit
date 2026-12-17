/// Default page size of [paginate].
const defaultPageSize = 50;

/// Streams every item of a paginated Forgejo list endpoint.
///
/// [fetchPage] receives a 1-based `page` and a page size `limit`, for example
/// `(page, limit) => client.repos.currentListRepos(page: page, limit: limit)`.
///
/// Servers cap the page size (Forgejo's default is 50), and a capped page
/// looks like a short last page. Paging therefore continues until an empty
/// page, which costs one extra request, and is correct for any [limit].
///
/// Set [stopAtShortPage] to stop at the first page with fewer than [limit]
/// items instead. That saves the extra request, but [limit] must then not
/// exceed the server's maximum page size. It is also the right choice for an
/// endpoint that ignores `page` (such an endpoint would never return an empty
/// page).
Stream<T> paginate<T>(
  Future<List<T>> Function(int page, int limit) fetchPage, {
  int limit = defaultPageSize,
  bool stopAtShortPage = false,
}) async* {
  if (limit < 1) throw ArgumentError.value(limit, 'limit', 'must be positive');
  for (var page = 1; ; page++) {
    final items = await fetchPage(page, limit);
    for (final item in items) {
      yield item;
    }
    if (items.isEmpty || (stopAtShortPage && items.length < limit)) return;
  }
}
