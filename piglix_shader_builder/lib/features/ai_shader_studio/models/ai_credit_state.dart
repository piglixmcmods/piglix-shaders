/// Canonical credit balance & interest-form status synced from Cloudflare D1.
class AiCreditState {
  static const int maxFreeCredits = 3;

  final int initialCredits;
  final int remainingCredits;
  final int totalUsed;
  final bool interestSubmitted;
  final bool? submittedInterested;
  final String experimentVersion;
  final bool quotaAvailable;
  final bool isLoaded;
  final bool isBackendConfigured;

  const AiCreditState({
    this.initialCredits = maxFreeCredits,
    this.remainingCredits = maxFreeCredits,
    this.totalUsed = 0,
    this.interestSubmitted = false,
    this.submittedInterested,
    this.experimentVersion = 'v1',
    this.quotaAvailable = true,
    this.isLoaded = false,
    this.isBackendConfigured = true,
  });

  bool get hasCredits => remainingCredits > 0;
  bool get isExhausted => isLoaded && remainingCredits <= 0;

  factory AiCreditState.fromJson(Map<String, dynamic> json) {
    final initC = (json['initialCredits'] as num?)?.toInt() ?? maxFreeCredits;
    final remC = (json['remainingCredits'] as num?)?.toInt() ?? 0;
    final used = (json['totalUsed'] as num?)?.toInt() ?? 0;
    return AiCreditState(
      initialCredits: initC.clamp(0, maxFreeCredits),
      remainingCredits: remC.clamp(0, maxFreeCredits),
      totalUsed: used < 0 ? 0 : used,
      interestSubmitted: json['interestSubmitted'] == true,
      submittedInterested: json['submittedInterested'] as bool?,
      experimentVersion: (json['experimentVersion'] as String?) ?? 'v1',
      quotaAvailable: json['quotaAvailable'] != false,
      isLoaded: true,
      isBackendConfigured: true,
    );
  }

  AiCreditState copyWith({
    int? initialCredits,
    int? remainingCredits,
    int? totalUsed,
    bool? interestSubmitted,
    bool? submittedInterested,
    String? experimentVersion,
    bool? quotaAvailable,
    bool? isLoaded,
    bool? isBackendConfigured,
  }) {
    return AiCreditState(
      initialCredits: initialCredits ?? this.initialCredits,
      remainingCredits: remainingCredits ?? this.remainingCredits,
      totalUsed: totalUsed ?? this.totalUsed,
      interestSubmitted: interestSubmitted ?? this.interestSubmitted,
      submittedInterested: submittedInterested ?? this.submittedInterested,
      experimentVersion: experimentVersion ?? this.experimentVersion,
      quotaAvailable: quotaAvailable ?? this.quotaAvailable,
      isLoaded: isLoaded ?? this.isLoaded,
      isBackendConfigured: isBackendConfigured ?? this.isBackendConfigured,
    );
  }
}
