import 'gbp_models.dart';

/// A link is fine when it is empty or starts with http:// or https://.
String? siteLinkProblem(String text) {
  final v = text.trim();
  if (v.isEmpty) return null;
  return RegExp(r'^https?://\S+$').hasMatch(v)
      ? null
      : 'Start with http:// or https://';
}

/// A brand shown in "Our Clients" on the public website.
class SiteClient {
  const SiteClient({
    required this.id,
    required this.name,
    this.logoUrl = '',
    this.website = '',
    this.sortOrder = 0,
    this.isActive = true,
  });

  factory SiteClient.fromJson(Map<String, dynamic> j) => SiteClient(
    id: asStr(j['id']),
    name: asStr(j['name']),
    logoUrl: asStr(j['logo_url']),
    website: asStr(j['website']),
    sortOrder: asInt(j['sort_order']),
    isActive: j['is_active'] != false,
  );

  final String id;
  final String name;
  final String logoUrl;
  final String website;
  final int sortOrder;
  final bool isActive;

  /// The server needs the name every time, so hiding sends everything.
  Map<String, dynamic> toBody({bool? isActive}) => {
    'name': name.trim(),
    'logo_url': logoUrl.trim().isEmpty ? null : logoUrl.trim(),
    'website': website.trim().isEmpty ? null : website.trim(),
    'sort_order': sortOrder,
    'is_active': isActive ?? this.isActive,
  };
}

/// A project shown in "Our Work" on the public website.
class SiteWork {
  const SiteWork({
    required this.id,
    required this.title,
    required this.category,
    this.imageUrl = '',
    this.link = '',
    this.description = '',
    this.sortOrder = 0,
    this.isActive = true,
  });

  factory SiteWork.fromJson(Map<String, dynamic> j) => SiteWork(
    id: asStr(j['id']),
    title: asStr(j['title']),
    category: asStr(j['category']),
    imageUrl: asStr(j['image_url']),
    link: asStr(j['link']),
    description: asStr(j['description']),
    sortOrder: asInt(j['sort_order']),
    isActive: j['is_active'] != false,
  );

  final String id;
  final String title;
  final String category;
  final String imageUrl;
  final String link;
  final String description;
  final int sortOrder;
  final bool isActive;

  Map<String, dynamic> toBody({bool? isActive}) => {
    'title': title.trim(),
    'category': category.trim(),
    'image_url': imageUrl.trim().isEmpty ? null : imageUrl.trim(),
    'link': link.trim().isEmpty ? null : link.trim(),
    'description': description.trim().isEmpty ? null : description.trim(),
    'sort_order': sortOrder,
    'is_active': isActive ?? this.isActive,
  };
}

class SiteWorkData {
  const SiteWorkData({required this.items, required this.categories});

  final List<SiteWork> items;

  /// The categories the server suggests.
  final List<String> categories;
}

/// Work grouped by category: the suggested categories first, in their order,
/// then any category an admin typed. Categories with nothing in them are left out.
List<(String, List<SiteWork>)> groupWork(
  List<SiteWork> items,
  List<String> categories,
) {
  final byCat = <String, List<SiteWork>>{};
  for (final w in items) {
    byCat.putIfAbsent(w.category, () => []).add(w);
  }
  final order = <String>[
    ...categories,
    ...byCat.keys.where((c) => !categories.contains(c)),
  ];
  return [
    for (final c in order)
      if (byCat[c]?.isNotEmpty ?? false) (c, byCat[c]!),
  ];
}
