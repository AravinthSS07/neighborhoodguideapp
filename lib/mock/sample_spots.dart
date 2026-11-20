import '../models/spot_card.dart';

final List<SpotCard> mockSampleSpots = [
  SpotCard(
    id: 'spot_01',
    mapsLink: 'https://maps.google.com/?q=Mylapore+Tank+Chennai',
    infoParagraph:
    'Tucked two lanes behind the temple tank, this tiny family stall serves crispy evening bajjis and filter coffee. Look for the blue wooden shutter.',
    photoUrls: [],
    spotName: 'Corner Filter Coffee & Bajji Stall',
    openHours: '4:30 PM - 8:30 PM',
    practicalTips: 'Cash preferred. Best visited before 6:00 PM rush.',
    greetingCard: 'Vanakkam! Oru filter coffee, please.',
    hourlyLimit: 6,
    currentVisitors: 2,
    vibeTags: ['Street Food', 'Quiet Walk', 'Local Coffee'],
  ),
  SpotCard(
    id: 'spot_02',
    mapsLink: 'https://maps.google.com/?q=Kapaleeshwarar+Temple+Chennai',
    infoParagraph:
    'A quiet courtyard brass workshop where third-generation artisans hand-carve traditional lamps. Visitors are welcome to watch from the doorway.',
    photoUrls: [],
    spotName: 'Heritage Brass Craft Courtyard',
    openHours: '10:00 AM - 6:00 PM',
    practicalTips: 'Ask politely before taking close-up photos.',
    greetingCard: 'Vanakkam! Ungal velai romba azhaga irukku.',
    hourlyLimit: 8,
    currentVisitors: 3,
    vibeTags: ['Local Crafts', 'Heritage', 'Slow Pace'],
  ),
];