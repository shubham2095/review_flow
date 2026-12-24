import 'gbp_models.dart';

/// A Business Development Manager login that the platform admin manages.
class BdmUser {
  const BdmUser({
    required this.id,
    required this.name,
    required this.email,
    this.phone = '',
    this.status = 'active',
    this.lastLoginAt,
    this.createdAt,
  });

  factory BdmUser.fromJson(Map<String, dynamic> j) => BdmUser(
    id: asStr(j['id']),
    name: asStr(j['name']),
    email: asStr(j['email']),
    phone: asStr(j['phone']),
    status: asStr(j['status']).isEmpty ? 'active' : asStr(j['status']),
    lastLoginAt: asDate(j['last_login_at']),
    createdAt: asDate(j['created_at']),
  );

  final String id;
  final String name;
  final String email;
  final String phone;
  final String status;
  final DateTime? lastLoginAt;
  final DateTime? createdAt;

  bool get isActive => status == 'active';
}

/// A CRM / developer key made for one customer. The secret is never listed.
class ApiKeyItem {
  const ApiKeyItem({
    required this.id,
    required this.name,
    required this.company,
    this.ownerEmail = '',
    this.masked = '',
    this.lastUsedAt,
    this.createdAt,
  });

  factory ApiKeyItem.fromJson(Map<String, dynamic> j) => ApiKeyItem(
    id: asInt(j['id']),
    name: asStr(j['name']),
    company: asStr(j['company']),
    ownerEmail: asStr(j['owner_email']),
    masked: asStr(j['masked']),
    lastUsedAt: asDate(j['last_used_at']),
    createdAt: asDate(j['created_at']),
  );

  final int id;
  final String name;
  final String company;
  final String ownerEmail;

  /// Something like eydia_••••ab12, enough to tell keys apart.
  final String masked;
  final DateTime? lastUsedAt;
  final DateTime? createdAt;
}

/// What the server returns when a key is made. [key] is shown once.
class NewApiKey {
  const NewApiKey({required this.key, required this.company});

  factory NewApiKey.fromJson(Map<String, dynamic> j) =>
      NewApiKey(key: asStr(j['key']), company: asStr(j['company']));

  final String key;
  final String company;
}
