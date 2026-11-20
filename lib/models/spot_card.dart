class SpotCard {
  final String id;
  final String state;
  final String mapsLink;
  final String infoParagraph;
  final List<String> photoUrls;
  final String spotName;
  final String openHours;
  final String practicalTips;
  final String greetingCard;
  final bool isTouristTrap;
  final int hourlyLimit;
  final int currentVisitors;
  final List<String> vibeTags;
  final bool isVerified;

  const SpotCard({
    required this.id,
    this.state = 'Tamil Nadu',
    required this.mapsLink,
    required this.infoParagraph,
    this.photoUrls = const [],
    this.spotName = 'Local Spot',
    this.openHours = 'Hours vary',
    this.practicalTips = '',
    this.greetingCard = '',
    this.isTouristTrap = false,
    this.hourlyLimit = 6,
    this.currentVisitors = 0,
    this.vibeTags = const [],
    this.isVerified = false,
  });

  factory SpotCard.fromMap(String id, Map<String, dynamic> data) {
    return SpotCard(
      id: id,
      state: (data['state'] ?? 'Tamil Nadu').toString(),
      mapsLink: (data['mapsLink'] ?? '').toString(),
      infoParagraph: (data['infoParagraph'] ?? '').toString(),
      photoUrls: List<String>.from(data['photoUrls'] ?? const []),
      spotName: (data['spotName'] ?? 'Local Spot').toString(),
      openHours: (data['openHours'] ?? 'Hours vary').toString(),
      practicalTips: (data['practicalTips'] ?? '').toString(),
      greetingCard: (data['greetingCard'] ?? '').toString(),
      isTouristTrap: data['isTouristTrap'] == true,
      hourlyLimit: (data['hourlyLimit'] as num?)?.toInt() ?? 6,
      currentVisitors: (data['currentVisitors'] as num?)?.toInt() ?? 0,
      vibeTags: List<String>.from(data['vibeTags'] ?? const []),
      isVerified: data['isVerified'] == true,
    );
  }

  Map<String, dynamic> toSubmissionMap() {
    return {
      'state': state,
      'mapsLink': mapsLink,
      'infoParagraph': infoParagraph,
      'photoUrls': photoUrls,
      'spotName': spotName,
      'openHours': openHours,
      'practicalTips': practicalTips,
      'greetingCard': greetingCard,
      'isTouristTrap': isTouristTrap,
      'hourlyLimit': hourlyLimit,
      'currentVisitors': currentVisitors,
      'vibeTags': vibeTags,
      'isVerified': isVerified,
    };
  }

  Map<String, dynamic> toMap() {
    return {
      'state': state,
      'mapsLink': mapsLink,
      'infoParagraph': infoParagraph,
      'photoUrls': photoUrls,
      'spotName': spotName,
      'openHours': openHours,
      'practicalTips': practicalTips,
      'greetingCard': greetingCard,
      'isTouristTrap': isTouristTrap,
      'hourlyLimit': hourlyLimit,
      'currentVisitors': currentVisitors,
      'vibeTags': vibeTags,
      'isVerified': true,
      'createdAt': DateTime.now().toIso8601String(),
    };
  }
}