/// The URL for a ticket list, with the status, search and page the server
/// understands. Blank values and page 1 are left out. [base] is the
/// company's own list (/support) or the super admin's list of every company.
String supportTicketsPath({
  String base = '/support/admin/all',
  String? status,
  String search = '',
  int page = 1,
}) {
  final q = <String, String>{
    if (status != null && status.isNotEmpty) 'status': status,
    if (search.trim().isNotEmpty) 'search': search.trim(),
    if (page > 1) 'page': '$page',
  };
  if (q.isEmpty) return base;
  return '$base?${Uri(queryParameters: q).query}';
}
