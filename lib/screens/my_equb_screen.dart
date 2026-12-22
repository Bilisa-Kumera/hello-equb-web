// ignore_for_file: deprecated_member_use, use_build_context_synchronously

import 'package:helloequb/utils/my_equbs_visibility.dart';

class PendingEqub {
  final String id;
  final String name;
  final String description;
  final String equbTypeId;
  final String nextRoundLotteryType;
  final String equbCategoryId;
  final int numberOfEqubers;
  final int equbAmount;
  final String status;
  final String? userId;
  final String staffId;
  final int currentRound;
  final int nextRound;
  final int groupLimit;
  final double serviceCharge;
  final DateTime startDate;
  final DateTime? endDate;
  final String? ethiopianStartDate;
  final String? ethiopianEndDate;
  final String? nextRoundDate;
  final String? nextRoundTime;
  final String state;
  final String branchId;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// When the current user joined this equb (from their payments), if known.
  final DateTime? userJoinedAt;

  final EqubType? equbType;
  final EqubCategoryss? equbCategory;
  final List<Equber>? equbers;
  final Branch? branch;
  final String? totalPaid;

  /// Derived from approved equb payments on the joined-list payload.
  final int lastPaidRound;

  /// Derived from approved equb payments on the joined-list payload.
  // final int lastPaidRound;

  PendingEqub({
    required this.id,
    required this.name,
    required this.description,
    required this.equbTypeId,
    required this.nextRoundLotteryType,
    required this.equbCategoryId,
    required this.numberOfEqubers,
    required this.equbAmount,
    required this.status,
    this.userId,
    required this.staffId,
    required this.currentRound,
    required this.nextRound,
    required this.groupLimit,
    required this.serviceCharge,
    required this.startDate,
    this.endDate,
    this.ethiopianStartDate,
    this.ethiopianEndDate,
    this.nextRoundDate,
    this.nextRoundTime,
    required this.state,
    required this.branchId,
    required this.createdAt,
    required this.updatedAt,
    this.userJoinedAt,
    this.equbType,
    this.equbCategory,
    this.equbers,
    this.branch,
    this.totalPaid,
    this.lastPaidRound = 0,
  });

  int get slotCount => (equbers?.isNotEmpty ?? false) ? equbers!.length : 1;

  /// Fully paid up for every lottery slot in this equb.
  bool get isFullyPaid =>
      lastPaidRound >= numberOfEqubers && numberOfEqubers > 0;

  /// Unpaid equbs stay on My Equbs. Fully paid equbs leave when completed, or
  /// when still open and the end date is at least 2 days past.
  bool get keepOnMyEqubs {
    return keepEqubOnMyEqubs(
      status: status,
      state: state,
      fullyPaid: isFullyPaid,
      endDate: resolveMyEqubsEndDate(
        endDate: endDate,
        startDate: startDate,
        numberOfRounds: numberOfEqubers,
        intervalDays: equbType?.interval,
        typeName: equbType?.name,
      ),
    );
  }

  /// Earliest payment by [currentUserId] on this equb ≈ when they joined.
  static DateTime? joinedAtFromJson(
      Map<String, dynamic> json, String? currentUserId) {
    if (currentUserId == null || currentUserId.isEmpty) return null;
    final payments = json['Payment'] ?? json['payments'];
    if (payments is! List) return null;

    DateTime? earliestRegistering;
    DateTime? earliestAny;
    for (final raw in payments) {
      if (raw is! Map) continue;
      final pUserId = raw['userId']?.toString() ?? '';
      final pEquberUserId = raw['equberUserId']?.toString() ?? '';
      if (pUserId != currentUserId && pEquberUserId != currentUserId) continue;
      final created = DateTime.tryParse(raw['createdAt']?.toString() ?? '');
      if (created == null) continue;
      final type = raw['type']?.toString().toLowerCase() ?? '';
      if (type.contains('registering')) {
        if (earliestRegistering == null ||
            created.isBefore(earliestRegistering)) {
          earliestRegistering = created;
        }
      }
      if (earliestAny == null || created.isBefore(earliestAny)) {
        earliestAny = created;
      }
    }
    return earliestRegistering ?? earliestAny;
  }

  /// Last paid-up-to round from joined-list `Payment` rows (no detail fetch).
  static int lastPaidRoundFromJson(Map<String, dynamic> json) {
    final fromApi = int.tryParse(json['userPaidRound']?.toString() ?? '');
    if (fromApi != null && fromApi > 0) return fromApi;

    final equbers = json['equbers'];
    if (equbers is List) {
      var fromSlot = 0;
      for (final raw in equbers) {
        if (raw is! Map) continue;
        final users = raw['users'];
        if (users is! List) continue;
        for (final user in users) {
          if (user is! Map) continue;
          final paid = int.tryParse(user['paidRound']?.toString() ?? '') ?? 0;
          if (paid > fromSlot) fromSlot = paid;
        }
      }
      if (fromSlot > 0) return fromSlot;
    }

    final payments = json['Payment'] ?? json['payments'];
    if (payments is! List || payments.isEmpty) return 0;

    final roundAmount = (json['equbAmount'] as num?)?.toInt() ?? 0;
    if (roundAmount <= 0) return 0;

    final slots = json['equbers'] is List ? (json['equbers'] as List).length : 1;
    final slotCount = slots > 0 ? slots : 1;

    var paymentSum = 0.0;
    var maxRound = 0;
    for (final raw in payments) {
      if (raw is! Map) continue;
      final type = raw['type']?.toString().toLowerCase() ?? '';
      if (type == 'lottery') continue;
      if (raw['approved'] != true) continue;
      if (raw['state']?.toString() == 'deleted') continue;

      paymentSum += (raw['amount'] as num?)?.toDouble() ?? 0;
      final round = int.tryParse(raw['round']?.toString() ?? '') ?? 0;
      if (round > maxRound) maxRound = round;
    }

    final fromSum = (paymentSum / (roundAmount * slotCount)).floor();
    return fromSum > maxRound ? fromSum : maxRound;
  }

  /// Newest join first. Falls back to equb [createdAt] when join time is unknown.
  static void sortByLatestJoined(List<PendingEqub> equbs) {
    equbs.sort((a, b) {
      final aDate = a.userJoinedAt ?? a.createdAt;
      final bDate = b.userJoinedAt ?? b.createdAt;
      return bDate.compareTo(aDate);
    });
  }

  factory PendingEqub.fromJson(
    Map<String, dynamic> json, {
    String? currentUserId,
  }) {
    return PendingEqub(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      nextRoundLotteryType: json['nextRoundLotteryType']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      equbTypeId: json['equbTypeId']?.toString() ?? '',
      equbCategoryId: json['equbCategoryId']?.toString() ?? '',
      numberOfEqubers: (json['numberOfEqubers'] as num?)?.toInt() ?? 0,
      equbAmount: (json['equbAmount'] as num?)?.toInt() ?? 0,
      status: json['status']?.toString() ?? '',
      userId: json['userId']?.toString(),
      staffId: json['staffId']?.toString() ?? '',
      currentRound: (json['currentRound'] as num?)?.toInt() ?? 1,
      nextRound: (json['nextRound'] as num?)?.toInt() ?? 1,
      groupLimit: (json['groupLimit'] as num?)?.toInt() ?? 1,
      serviceCharge: (json['serviceCharge'] as num?)?.toDouble() ?? 0.0,
      startDate: DateTime.tryParse(json['startDate']?.toString() ?? '') ?? DateTime.now(),
      endDate: json['endDate'] != null ? DateTime.tryParse(json['endDate'].toString()) : null,
      ethiopianStartDate: json['ethiopianStartDate'] as String?,
      ethiopianEndDate: json['ethiopianEndDate'] as String?,
      nextRoundDate: json['nextRoundDate']?.toString(),
      nextRoundTime: json['nextRoundTime']?.toString(),
      state: json['state']?.toString() ?? 'active',
      branchId: json['branchId']?.toString() ?? '',
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(json['updatedAt']?.toString() ?? '') ?? DateTime.now(),
      userJoinedAt: joinedAtFromJson(json, currentUserId),
      equbType: json['equbType'] is Map
          ? EqubType.fromJson(Map<String, dynamic>.from(json['equbType']))
          : null,
      equbCategory: json['equbCategory'] is Map
          ? EqubCategoryss.fromJson(Map<String, dynamic>.from(json['equbCategory']))
          : null,
      equbers: json['equbers'] is List
          ? (json['equbers'] as List)
              .whereType<Map>()
              .map((x) => Equber.fromJson(Map<String, dynamic>.from(x)))
              .toList()
          : null,
      branch: json['branch'] is Map
          ? Branch.fromJson(Map<String, dynamic>.from(json['branch']))
          : null,
      totalPaid: json['totalPaid']?.toString() ?? json['total_paid']?.toString(),
      lastPaidRound: lastPaidRoundFromJson(json),
    );
  }
}

class EqubType {
  final String id;
  final String name;
  final int? interval;

  EqubType({
    required this.id,
    required this.name,
    this.interval,
  });

  factory EqubType.fromJson(Map<String, dynamic> json) {
    return EqubType(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      interval: (json['interval'] as num?)?.toInt(),
    );
  }
}

class EqubCategoryss {
  final String id;
  final String name;
  final bool needsRequest;
  bool isSaving;

  EqubCategoryss(
      {required this.id,
      required this.name,
      required this.needsRequest,
      required this.isSaving});

  factory EqubCategoryss.fromJson(Map<String, dynamic> json) {
    return EqubCategoryss(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        needsRequest: json['needsRequest'] == true,
        isSaving: json['isSaving'] == true);
  }
}

class Equber {
  final String id;

  Equber({required this.id});

  factory Equber.fromJson(Map<String, dynamic> json) {
    return Equber(
      id: json['id']?.toString() ?? '',
    );
  }
}

class Branch {
  final String id;
  final String name;

  Branch({required this.id, required this.name});

  factory Branch.fromJson(Map<String, dynamic> json) {
    return Branch(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
    );
  }
}

class EqubCache {
  static final Map<String, List<PendingEqub>> _cache = {};

  static List<PendingEqub>? get(String key) => _cache[key];
  static void set(String key, List<PendingEqub> value) {
    _cache[key] = value;
  }
}
