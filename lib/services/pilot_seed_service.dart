import 'package:cloud_firestore/cloud_firestore.dart';

class PilotSeedService {
  static Future<void> seedPilotSpots({bool force = false}) async {
    final spotsRef = FirebaseFirestore.instance.collection('spots');

    if (!force) {
      final existing = await spotsRef.limit(1).get();
      if (existing.docs.isNotEmpty) return;
    }

    final now = DateTime.now().toIso8601String();

    final pilotSpots = [
      {
        'mapsLink': 'https://maps.google.com/?q=Mylapore+Tank+Chennai',
        'infoParagraph':
        'Tucked two lanes behind the temple tank, this tiny family stall serves crispy evening bajjis and filter coffee. Look for the blue wooden shutter.',
        'photoUrls': <String>[],
        'spotName': 'Corner Filter Coffee & Bajji Stall',
        'openHours': '4:30 PM - 8:30 PM',
        'practicalTips': 'Cash preferred. Best visited before 6:00 PM rush.',
        'greetingCard': 'Vanakkam! Oru filter coffee, please.',
        'isTouristTrap': false,
        'hourlyLimit': 6,
        'currentVisitors': 2,
        'vibeTags': ['Street Food', 'Quiet Walk', 'Local Coffee'],
        'isVerified': true,
        'createdAt': now,
      },
      {
        'mapsLink': 'https://maps.google.com/?q=Kapaleeshwarar+Temple+Chennai',
        'infoParagraph':
        'A quiet courtyard brass workshop where third-generation artisans hand-carve traditional lamps. Visitors are welcome to watch from the doorway.',
        'photoUrls': <String>[],
        'spotName': 'Heritage Brass Craft Courtyard',
        'openHours': '10:00 AM - 6:00 PM',
        'practicalTips': 'Ask politely before taking close-up photos.',
        'greetingCard': 'Vanakkam! Ungal velai romba azhaga irukku.',
        'isTouristTrap': false,
        'hourlyLimit': 8,
        'currentVisitors': 3,
        'vibeTags': ['Local Crafts', 'Heritage', 'Slow Pace'],
        'isVerified': true,
        'createdAt': now,
      },
      {
        'mapsLink': 'https://maps.google.com/?q=Luz+Church+Road+Mylapore',
        'infoParagraph':
        'An old shaded bookshop stacked floor-to-ceiling with out-of-print Tamil literature, vintage maps, and local history paperbacks.',
        'photoUrls': <String>[],
        'spotName': 'Luz Corner Antiquarian Books',
        'openHours': '10:30 AM - 7:30 PM',
        'practicalTips': 'Closed for afternoon break between 1:30 PM and 4:00 PM.',
        'greetingCard': 'Vanakkam! Pazhaya puthagangal enga irukku?',
        'isTouristTrap': false,
        'hourlyLimit': 5,
        'currentVisitors': 1,
        'vibeTags': ['Heritage', 'Quiet Walk', 'Slow Pace'],
        'isVerified': true,
        'createdAt': now,
      },
      {
        'mapsLink': 'https://maps.google.com/?q=East+Mada+Street+Mylapore',
        'infoParagraph':
        'Third-generation flower stringers weave dense jasmine and marigold garlands on banana fiber right outside the south gate every morning.',
        'photoUrls': <String>[],
        'spotName': 'South Gate Jasmine Weavers Alley',
        'openHours': '6:00 AM - 11:00 AM',
        'practicalTips': 'Morning light before 8:30 AM is ideal for walking.',
        'greetingCard': 'Vanakkam! Oru muzham malli poo evlo?',
        'isTouristTrap': false,
        'hourlyLimit': 8,
        'currentVisitors': 4,
        'vibeTags': ['Local Crafts', 'Heritage', 'Quiet Walk'],
        'isVerified': true,
        'createdAt': now,
      },
      {
        'mapsLink': 'https://maps.google.com/?q=Kutchery+Road+Mylapore',
        'infoParagraph':
        'A four-table morning tiffin room known for wood-fired pongal and freshly ground coconut chutney served on cut plantain leaves.',
        'photoUrls': <String>[],
        'spotName': 'Kutchery Lane Wood-Fired Tiffin Room',
        'openHours': '7:00 AM - 10:30 AM',
        'practicalTips': 'Pongal finishes by 9:30 AM. Carry exact change.',
        'greetingCard': 'Vanakkam! Oru plate ven pongal, please.',
        'isTouristTrap': false,
        'hourlyLimit': 6,
        'currentVisitors': 2,
        'vibeTags': ['Street Food', 'Local Coffee'],
        'isVerified': true,
        'createdAt': now,
      },
      {
        'mapsLink': 'https://maps.google.com/?q=Santhome+High+Road+Chennai',
        'infoParagraph':
        'A breezy coastal promenade stretch away from the main beach crowds where local fishermen mend nets under casuarina trees.',
        'photoUrls': <String>[],
        'spotName': 'Casuarina Net-Mending Shore Walk',
        'openHours': '5:30 AM - 6:30 PM',
        'practicalTips': 'Best visited near sunset for cool sea breeze.',
        'greetingCard': 'Vanakkam! Inga nadakkalam-a?',
        'isTouristTrap': false,
        'hourlyLimit': 10,
        'currentVisitors': 3,
        'vibeTags': ['Quiet Walk', 'Slow Pace'],
        'isVerified': true,
        'createdAt': now,
      },
      {
        'mapsLink': 'https://maps.google.com/?q=RK+Mutt+Road+Mylapore',
        'infoParagraph':
        'A tiny pottery kiln courtyard selling unglazed red-clay water pots, curd setters, and hand-painted terracotta diyas.',
        'photoUrls': <String>[],
        'spotName': 'Mutt Road Terracotta Kiln',
        'openHours': '9:30 AM - 6:30 PM',
        'practicalTips': 'Ask to see the cooling shed at the back.',
        'greetingCard': 'Vanakkam! Chinna man paanai irukka?',
        'isTouristTrap': false,
        'hourlyLimit': 6,
        'currentVisitors': 1,
        'vibeTags': ['Local Crafts', 'Slow Pace'],
        'isVerified': true,
        'createdAt': now,
      },
      {
        'mapsLink': 'https://maps.google.com/?q=Mandaveli+Station+Road+Chennai',
        'infoParagraph':
        'A 60-year-old rose-milk and badam-kheer counter tucked beside a cycle repair shop, chilled using traditional brass ice churners.',
        'photoUrls': <String>[],
        'spotName': 'Old Station Brass-Churned Rose Milk',
        'openHours': '11:00 AM - 9:00 PM',
        'practicalTips': 'Ask for less sugar if you prefer a lighter drink.',
        'greetingCard': 'Vanakkam! Oru rose milk, sugar kammi-ya.',
        'isTouristTrap': false,
        'hourlyLimit': 6,
        'currentVisitors': 2,
        'vibeTags': ['Street Food', 'Local Coffee'],
        'isVerified': true,
        'createdAt': now,
      },
      {
        'mapsLink': 'https://maps.google.com/?q=Marina+Beach+Main+Entrance+Chennai',
        'infoParagraph':
        'Overcrowded commercial souvenir strip with inflated tourist pricing and heavy tour bus traffic.',
        'photoUrls': <String>[],
        'spotName': 'Main Beach Souvenir Plaza',
        'openHours': '9:00 AM - 10:00 PM',
        'practicalTips': 'Flagged as commercial tourist zone.',
        'greetingCard': '',
        'isTouristTrap': true,
        'hourlyLimit': 50,
        'currentVisitors': 48,
        'vibeTags': ['Street Food'],
        'isVerified': true,
        'createdAt': now,
      },
      {
        'mapsLink': 'https://maps.google.com/?q=Express+Avenue+Mall+Chennai',
        'infoParagraph':
        'Large commercial shopping mall food court with standard chain outlets rather than neighborhood culture.',
        'photoUrls': <String>[],
        'spotName': 'Central Commercial Mall Food Court',
        'openHours': '10:00 AM - 10:00 PM',
        'practicalTips': 'Flagged as commercial chain zone.',
        'greetingCard': '',
        'isTouristTrap': true,
        'hourlyLimit': 100,
        'currentVisitors': 85,
        'vibeTags': ['Street Food', 'Local Coffee'],
        'isVerified': true,
        'createdAt': now,
      },
    ];

    final batch = FirebaseFirestore.instance.batch();
    for (final spot in pilotSpots) {
      final docRef = spotsRef.doc();
      batch.set(docRef, spot);
    }
    await batch.commit();
  }
}