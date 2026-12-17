import 'package:latlong2/latlong.dart';

import '../../models/institute.dart';

/// Islamabad / Rawalpindi higher-education institutes available from Day 1.
///
/// This list seeds the Firestore `institutes` collection (Admin panel >
/// "Seed institutes"). Firestore is the source of truth afterwards, so new
/// institutes can be added without an app release; the app falls back to
/// this list when offline or before seeding.
///
/// Coordinates are approximate main-gate locations. `emailDomains` match the
/// domain itself and any sub-domain (e.g. `isbstudent.comsats.edu.pk`).
const islamabadInstitutes = <Institute>[
  Institute(
    id: 'comsats-isb',
    name: 'COMSATS University Islamabad',
    shortName: 'COMSATS',
    campus: 'Park Road, Chak Shahzad',
    emailDomains: ['comsats.edu.pk'],
    lat: 33.6518,
    lng: 73.1566,
  ),
  Institute(
    id: 'nust-h12',
    name: 'National University of Sciences & Technology',
    shortName: 'NUST',
    campus: 'H-12',
    emailDomains: ['nust.edu.pk', 'seecs.edu.pk', 'smme.edu.pk', 'nbs.edu.pk', 'scee.edu.pk'],
    lat: 33.6425,
    lng: 72.9930,
  ),
  Institute(
    id: 'fast-isb',
    name: 'FAST-NUCES Islamabad',
    shortName: 'FAST',
    campus: 'H-11/4',
    emailDomains: ['nu.edu.pk'],
    lat: 33.6561,
    lng: 73.0164,
  ),
  Institute(
    id: 'bahria-e8',
    name: 'Bahria University Islamabad',
    shortName: 'Bahria',
    campus: 'E-8',
    emailDomains: ['bahria.edu.pk'],
    lat: 33.7149,
    lng: 73.0270,
  ),
  Institute(
    id: 'air-e9',
    name: 'Air University',
    shortName: 'Air Uni',
    campus: 'E-9',
    emailDomains: ['au.edu.pk'],
    lat: 33.7130,
    lng: 73.0247,
  ),
  Institute(
    id: 'qau',
    name: 'Quaid-i-Azam University',
    shortName: 'QAU',
    campus: 'University Road',
    emailDomains: ['qau.edu.pk'],
    lat: 33.7470,
    lng: 73.1385,
  ),
  Institute(
    id: 'iiui',
    name: 'International Islamic University Islamabad',
    shortName: 'IIUI',
    campus: 'H-10',
    emailDomains: ['iiu.edu.pk'],
    lat: 33.6588,
    lng: 73.0263,
  ),
  Institute(
    id: 'numl',
    name: 'National University of Modern Languages',
    shortName: 'NUML',
    campus: 'H-9',
    emailDomains: ['numl.edu.pk'],
    lat: 33.6625,
    lng: 73.0562,
  ),
  Institute(
    id: 'riphah',
    name: 'Riphah International University',
    shortName: 'Riphah',
    campus: 'I-14 / Westridge',
    emailDomains: ['riphah.edu.pk'],
    lat: 33.6274,
    lng: 73.0181,
  ),
  Institute(
    id: 'ist',
    name: 'Institute of Space Technology',
    shortName: 'IST',
    campus: 'Islamabad Highway',
    emailDomains: ['ist.edu.pk'],
    lat: 33.5294,
    lng: 73.1586,
  ),
  Institute(
    id: 'pieas',
    name: 'Pakistan Institute of Engineering & Applied Sciences',
    shortName: 'PIEAS',
    campus: 'Nilore',
    emailDomains: ['pieas.edu.pk'],
    lat: 33.6487,
    lng: 73.2595,
  ),
  Institute(
    id: 'cust',
    name: 'Capital University of Science & Technology',
    shortName: 'CUST',
    campus: 'Islamabad Expressway, Zone-V',
    emailDomains: ['cust.edu.pk', 'cust.pk'],
    lat: 33.5367,
    lng: 73.1680,
  ),
  Institute(
    id: 'nutech',
    name: 'National University of Technology',
    shortName: 'NUTECH',
    campus: 'I-12',
    emailDomains: ['nutech.edu.pk'],
    lat: 33.6371,
    lng: 73.0533,
  ),
  Institute(
    id: 'fui',
    name: 'Foundation University Islamabad',
    shortName: 'FUI',
    campus: 'DHA Phase I / FUSST Rawalpindi',
    emailDomains: ['fui.edu.pk'],
    lat: 33.5420,
    lng: 73.1050,
  ),
  Institute(
    id: 'ndu',
    name: 'National Defence University',
    shortName: 'NDU',
    campus: 'E-9',
    emailDomains: ['ndu.edu.pk'],
    lat: 33.7155,
    lng: 73.0350,
  ),
  Institute(
    id: 'pide',
    name: 'Pakistan Institute of Development Economics',
    shortName: 'PIDE',
    campus: 'QAU Campus',
    emailDomains: ['pide.edu.pk', 'pide.org.pk'],
    lat: 33.7390,
    lng: 73.1375,
  ),
  Institute(
    id: 'stmu',
    name: 'Shifa Tameer-e-Millat University',
    shortName: 'Shifa',
    campus: 'H-8/4',
    emailDomains: ['stmu.edu.pk'],
    lat: 33.6779,
    lng: 73.0710,
  ),
  Institute(
    id: 'szabmu',
    name: 'Shaheed Zulfiqar Ali Bhutto Medical University',
    shortName: 'SZABMU',
    campus: 'PIMS, G-8/3',
    emailDomains: ['szabmu.edu.pk'],
    lat: 33.7000,
    lng: 73.0500,
  ),
  Institute(
    id: 'szabist-isb',
    name: 'SZABIST Islamabad',
    shortName: 'SZABIST',
    campus: 'H-8/4',
    emailDomains: ['szabist-isb.edu.pk', 'szabist.edu.pk'],
    lat: 33.6760,
    lng: 73.0680,
  ),
  Institute(
    id: 'fjwu',
    name: 'Fatima Jinnah Women University',
    shortName: 'FJWU',
    campus: 'The Mall, Rawalpindi',
    emailDomains: ['fjwu.edu.pk'],
    lat: 33.5873,
    lng: 73.0647,
  ),
  Institute(
    id: 'uaar',
    name: 'PMAS Arid Agriculture University',
    shortName: 'Arid Uni',
    campus: 'Murree Road, Rawalpindi',
    emailDomains: ['uaar.edu.pk'],
    lat: 33.6497,
    lng: 73.0817,
  ),
];

/// Quick pickup presets for the map and the Offer-a-Ride flow.
const pickupPresets = <PlacePreset>[
  PlacePreset('G-11', 33.6687, 72.9978),
  PlacePreset('G-10', 33.6760, 73.0130),
  PlacePreset('G-9', 33.6880, 73.0290),
  PlacePreset('G-13', 33.6510, 72.9720),
  PlacePreset('F-10', 33.6950, 73.0110),
  PlacePreset('F-11', 33.6840, 72.9880),
  PlacePreset('F-7', 33.7215, 73.0525),
  PlacePreset('E-11', 33.6990, 72.9770),
  PlacePreset('D-12', 33.7090, 72.9580),
  PlacePreset('I-8', 33.6670, 73.0750),
  PlacePreset('I-10', 33.6480, 73.0390),
  PlacePreset('Blue Area', 33.7100, 73.0590),
  PlacePreset('Bahria Town Ph-4', 33.5280, 73.1020),
  PlacePreset('DHA Phase 2', 33.5270, 73.1560),
  PlacePreset('PWD', 33.5700, 73.1410),
  PlacePreset('Saddar RWP', 33.5960, 73.0510),
  PlacePreset('Satellite Town', 33.6330, 73.0670),
  PlacePreset('6th Road', 33.6400, 73.0760),
];

class PlacePreset {
  const PlacePreset(this.label, this.lat, this.lng);
  final String label;
  final double lat;
  final double lng;
  LatLng get latLng => LatLng(lat, lng);
}

/// Islamabad centre (roughly Zero Point) for the initial camera.
const islamabadCenter = LatLng(33.6844, 73.0479);

Institute? instituteById(String? id) {
  if (id == null) return null;
  for (final i in islamabadInstitutes) {
    if (i.id == id) return i;
  }
  return null;
}
