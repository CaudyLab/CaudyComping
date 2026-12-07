// Matériel de camping à acheter (ou déjà acheté), avec lien boutique.

enum AccessoryCategory {
  tente('Tente / abri', '⛺', 0xFF2E7D32),
  couchage('Couchage', '🛏️', 0xFF6A1B9A),
  cuisine('Cuisine', '🍳', 0xFFD84315),
  eclairage('Éclairage', '🔦', 0xFFF9A825),
  navigation('Navigation', '🧭', 0xFF0288D1),
  rangement('Rangement', '🎒', 0xFF00695C),
  autre('Autre', '🛒', 0xFF455A64);

  const AccessoryCategory(this.label, this.emoji, this.colorValue);

  final String label;
  final String emoji;
  final int colorValue;

  static AccessoryCategory fromName(String? name) {
    for (final category in AccessoryCategory.values) {
      if (category.name == name) return category;
    }
    return AccessoryCategory.autre;
  }
}

class Accessory {
  final String id;
  final String name;
  final AccessoryCategory category;
  final String url;
  final double? price;
  final String note;
  final bool isPurchased;
  final DateTime createdAt;

  const Accessory({
    required this.id,
    required this.name,
    required this.category,
    required this.url,
    required this.price,
    required this.note,
    required this.isPurchased,
    required this.createdAt,
  });

  String get priceLabel => formatPrice(price);

  static String formatPrice(double? value) {
    if (value == null || value <= 0) return '';
    final amount = value == value.roundToDouble()
        ? value.toStringAsFixed(0)
        : value.toStringAsFixed(2).replaceAll('.', ',');
    return '$amount €';
  }

  Accessory copyWith({
    String? name,
    AccessoryCategory? category,
    String? url,
    double? price,
    bool clearPrice = false,
    String? note,
    bool? isPurchased,
  }) {
    return Accessory(
      id: id,
      name: name ?? this.name,
      category: category ?? this.category,
      url: url ?? this.url,
      price: clearPrice ? null : (price ?? this.price),
      note: note ?? this.note,
      isPurchased: isPurchased ?? this.isPurchased,
      createdAt: createdAt,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'category': category.name,
        'url': url,
        'price': price,
        'note': note,
        'isPurchased': isPurchased ? 1 : 0,
        'createdAt': createdAt.millisecondsSinceEpoch,
      };

  factory Accessory.fromMap(Map<String, Object?> map) => Accessory(
        id: map['id'] as String,
        name: map['name'] as String,
        category: AccessoryCategory.fromName(map['category'] as String?),
        url: (map['url'] as String?) ?? '',
        price: (map['price'] as num?)?.toDouble(),
        note: (map['note'] as String?) ?? '',
        isPurchased: (map['isPurchased'] as int?) == 1,
        createdAt: DateTime.fromMillisecondsSinceEpoch(map['createdAt'] as int),
      );
}
