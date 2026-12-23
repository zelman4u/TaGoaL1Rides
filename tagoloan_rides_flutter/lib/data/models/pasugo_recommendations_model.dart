import 'package:flutter/foundation.dart';

import 'models.dart';

@immutable
class BuyAgainItemModel {
  const BuyAgainItemModel({
    required this.name,
    required this.quantity,
    required this.sizeOrVariant,
    required this.estimatedPrice,
    required this.instructions,
  });

  final String name;
  final int quantity;
  final String sizeOrVariant;
  final double estimatedPrice;
  final String instructions;

  factory BuyAgainItemModel.fromJson(Map<String, dynamic> json) {
    return BuyAgainItemModel(
      name: (json['name'] ?? '').toString(),
      quantity: (json['quantity'] as num?)?.toInt() ?? 1,
      sizeOrVariant: (json['sizeOrVariant'] ?? '').toString(),
      estimatedPrice: (json['estimatedPrice'] as num?)?.toDouble() ?? 0.0,
      instructions: (json['instructions'] ?? '').toString(),
    );
  }
}

@immutable
class BuyAgainOrderModel {
  const BuyAgainOrderModel({
    required this.orderId,
    required this.storeName,
    required this.category,
    required this.storeLocation,
    required this.deliveryLocation,
    required this.deliveryInstructions,
    required this.paymentMethod,
    required this.items,
    required this.orderCount,
    required this.distanceFromRefKm,
    required this.status,
    required this.lastOrderedAt,
    this.storeId,
    this.maxBudget,
  });

  final String orderId;
  final String? storeId;
  final String storeName;
  final String category;
  final GeoPoint storeLocation;
  final GeoPoint deliveryLocation;
  final String deliveryInstructions;
  final String paymentMethod;
  final double? maxBudget;
  final List<BuyAgainItemModel> items;
  final int orderCount;
  final double distanceFromRefKm;
  final String status;
  final String lastOrderedAt;

  String get itemsSummary => items
      .map((i) => '${i.quantity}× ${i.name}${i.sizeOrVariant.isNotEmpty ? ' (${i.sizeOrVariant})' : ''}')
      .join(', ');

  factory BuyAgainOrderModel.fromJson(Map<String, dynamic> json) {
    return BuyAgainOrderModel(
      orderId: (json['orderId'] ?? '').toString(),
      storeId: json['storeId']?.toString(),
      storeName: (json['storeName'] ?? '').toString(),
      category: (json['category'] ?? 'Food & Drinks').toString(),
      storeLocation: GeoPoint.fromJson(
        (json['storeLocation'] as Map<String, dynamic>?) ?? const {},
      ),
      deliveryLocation: GeoPoint.fromJson(
        (json['deliveryLocation'] as Map<String, dynamic>?) ?? const {},
      ),
      deliveryInstructions: (json['deliveryInstructions'] ?? '').toString(),
      paymentMethod: (json['paymentMethod'] ?? 'cash').toString(),
      maxBudget: (json['maxBudget'] as num?)?.toDouble(),
      items: (json['items'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(BuyAgainItemModel.fromJson)
          .toList(),
      orderCount: (json['orderCount'] as num?)?.toInt() ?? 1,
      distanceFromRefKm: (json['distanceFromRefKm'] as num?)?.toDouble() ?? 0.0,
      status: (json['status'] ?? 'completed').toString(),
      lastOrderedAt: (json['lastOrderedAt'] ?? '').toString(),
    );
  }
}

@immutable
class SameItemStoreRecommendation {
  const SameItemStoreRecommendation({
    required this.itemName,
    required this.sizeOrVariant,
    required this.estimatedPrice,
    required this.previousStoreName,
    required this.recommendedStoreId,
    required this.recommendedStoreName,
    required this.recommendedCategory,
    required this.recommendedLocation,
    required this.distanceKm,
    required this.reason,
    required this.isNearestStore,
  });

  final String itemName;
  final String sizeOrVariant;
  final double estimatedPrice;
  final String previousStoreName;
  final String recommendedStoreId;
  final String recommendedStoreName;
  final String recommendedCategory;
  final GeoPoint recommendedLocation;
  final double distanceKm;
  final String reason;
  final bool isNearestStore;

  factory SameItemStoreRecommendation.fromJson(Map<String, dynamic> json) {
    return SameItemStoreRecommendation(
      itemName: (json['itemName'] ?? '').toString(),
      sizeOrVariant: (json['sizeOrVariant'] ?? '').toString(),
      estimatedPrice: (json['estimatedPrice'] as num?)?.toDouble() ?? 0.0,
      previousStoreName: (json['previousStoreName'] ?? '').toString(),
      recommendedStoreId: (json['recommendedStoreId'] ?? '').toString(),
      recommendedStoreName: (json['recommendedStoreName'] ?? '').toString(),
      recommendedCategory: (json['recommendedCategory'] ?? 'Food & Drinks').toString(),
      recommendedLocation: GeoPoint.fromJson(
        (json['recommendedLocation'] as Map<String, dynamic>?) ?? const {},
      ),
      distanceKm: (json['distanceKm'] as num?)?.toDouble() ?? 0.0,
      reason: (json['reason'] ?? '').toString(),
      isNearestStore: json['isNearestStore'] == true,
    );
  }
}

@immutable
class RecentDeliveryLocationModel {
  const RecentDeliveryLocationModel({
    required this.location,
    required this.useCount,
    required this.lastUsedAt,
  });

  final GeoPoint location;
  final int useCount;
  final String lastUsedAt;

  factory RecentDeliveryLocationModel.fromJson(Map<String, dynamic> json) {
    return RecentDeliveryLocationModel(
      location: GeoPoint.fromJson(
        (json['location'] as Map<String, dynamic>?) ?? const {},
      ),
      useCount: (json['useCount'] as num?)?.toInt() ?? 1,
      lastUsedAt: (json['lastUsedAt'] ?? '').toString(),
    );
  }
}

@immutable
class PasugoRecommendationsResponse {
  const PasugoRecommendationsResponse({
    required this.hasPreviousOrders,
    required this.totalSavedOrders,
    required this.totalSavedItems,
    required this.buyAgainOrders,
    required this.sameItemAlternativeStores,
    required this.recentDeliveryLocations,
  });

  final bool hasPreviousOrders;
  final int totalSavedOrders;
  final int totalSavedItems;
  final List<BuyAgainOrderModel> buyAgainOrders;
  final List<SameItemStoreRecommendation> sameItemAlternativeStores;
  final List<RecentDeliveryLocationModel> recentDeliveryLocations;

  factory PasugoRecommendationsResponse.fromJson(Map<String, dynamic> json) {
    return PasugoRecommendationsResponse(
      hasPreviousOrders: json['hasPreviousOrders'] == true,
      totalSavedOrders: (json['totalSavedOrders'] as num?)?.toInt() ?? 0,
      totalSavedItems: (json['totalSavedItems'] as num?)?.toInt() ?? 0,
      buyAgainOrders: (json['buyAgainOrders'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(BuyAgainOrderModel.fromJson)
          .toList(),
      sameItemAlternativeStores:
          (json['sameItemAlternativeStores'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(SameItemStoreRecommendation.fromJson)
              .toList(),
      recentDeliveryLocations:
          (json['recentDeliveryLocations'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(RecentDeliveryLocationModel.fromJson)
              .toList(),
    );
  }
}
