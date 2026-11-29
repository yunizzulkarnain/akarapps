import 'package:geocoding/geocoding.dart';
import 'package:akarapps/features/solat/services/location_zone.dart';
import 'package:akarapps/features/solat/services/zone_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('reads the zone API reply (real reply for Kajang)', () {
    final (zone, district) = parseZoneResponse(
      '{"zone":"SGR01","state":"SGR","district":"Hulu Langat"}',
    );
    expect(zone, 'SGR01');
    expect(district, 'Hulu Langat');
  });

  test('outside Malaysia gives a clear problem', () {
    expect(() => parseZoneResponse('[]'), throwsA(isA<LocationProblem>()));
  });

  test('town name prefers locality', () {
    expect(
      pickPlaceName(
        Placemark(locality: 'Kajang', subAdministrativeArea: 'Hulu Langat'),
      ),
      'Kajang',
    );
    expect(
      pickPlaceName(Placemark(locality: ' ', subAdministrativeArea: 'Sepang')),
      'Sepang',
    );
    expect(pickPlaceName(Placemark()), isNull);
  });

  test('ZoneStore auto and manual modes', () async {
    SharedPreferences.setMockInitialValues({});
    await ZoneStore.saveAuto('SGR01', 'Kajang');
    expect(await ZoneStore.load(), 'SGR01');
    expect(await ZoneStore.loadPlace(), 'Kajang');
    expect(await ZoneStore.isAuto(), true);
    await ZoneStore.save('WLY01');
    expect(await ZoneStore.loadPlace(), isNull);
    expect(await ZoneStore.isAuto(), false);
  });
}
