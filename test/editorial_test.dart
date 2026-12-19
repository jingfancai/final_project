import 'dart:typed_data';
import 'package:mid_project_template/destinations.dart';
import 'package:mid_project_template/trip_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mid_project_template/editorial.dart';
import 'package:mid_project_template/models.dart';
import 'package:mid_project_template/photo_picker.dart';
import 'package:mid_project_template/trip_photos.dart';

void main() {
  const trip = Item(
    id: 7,
    title: '부산',
    subtitle: '',
    image: '',
    startDate: '2028-03-01',
    endDate: '2028-03-02',
  );
  test('compact labels preserve place identity and custom titles', () {
    const city = DestinationInfo(
      'JP',
      '일본',
      ['Tokyo', '도쿄'],
      photoUrl: '',
      geoId: 123,
    );
    final saved = trip.copyWith(
      title: '도쿄, Tokyo, 일본 여행',
      destination: '도쿄, Tokyo, 일본',
      selectedPlace: city,
    );
    expect(saved.displayTitle, '도쿄 여행');
    expect(saved.displayLocation, '도쿄 · 일본');
    expect(saved.compactDates, '2028.03.01 – 03.02');
    expect(saved.copyWith(title: '나의 봄').displayTitle, '나의 봄');
    expect(saved.selectedPlace?.geoId, 123);
    expect(saved.title, '도쿄, Tokyo, 일본 여행');
  });
  testWidgets('phone editor keeps the header above the keyboard', (t) async {
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: TripEditor(save: (item) async => item)),
      ),
    );
    t.view.viewInsets = const FakeViewPadding(bottom: 280);
    await t.pumpAndSettle();
    expect(find.text('저장').hitTestable(), findsOneWidget);
    expect(find.text('취소').hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  test('countdown uses calendar days across leap day', () {
    expect(departureLabel(trip, DateTime(2028, 2, 28, 23)), '출발 2일 전');
    expect(departureLabel(trip, DateTime(2028, 3, 1)), isNull);
    expect(
      departureLabel(trip.copyWith(endDate: 'bad'), DateTime(2028, 2, 1)),
      isNull,
    );
  });
  test('photo draft rejects excess picks before decoding', () async {
    await expectLater(
      selectTripPhotos(
        ({required int limit}) async => [Uint8List(0), Uint8List(0)],
        1,
      ),
      throwsA(isA<PhotoSelectionException>()),
    );
  });
  testWidgets('compact photo keeps both actions accessible', (t) async {
    var hits = 0;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 132,
            height: 202,
            child: PhotoCaption(
              compact: true,
              photo: const SizedBox(),
              title: '부산에서의 여름 바다 산책',
              caption: '바다와 산책',
              actions: [
                IconButton(
                  icon: const Icon(Icons.bookmark),
                  onPressed: () => hits++,
                ),
                IconButton(
                  icon: const Icon(Icons.delete),
                  onPressed: () => hits++,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await t.tap(find.byIcon(Icons.bookmark));
    await t.tap(find.byIcon(Icons.delete));
    expect(hits, 2);
    expect(t.takeException(), isNull);
  });
}
