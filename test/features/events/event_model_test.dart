import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import '../../../lib/features/events/data/models/event_model.dart';
import '../../../lib/features/events/domain/entities/event.dart';

void main() {
  final createdAt = DateTime.utc(2026, 1, 1);
  final startsAt = DateTime.utc(2026, 5, 1, 9);
  final endsAt = DateTime.utc(2026, 5, 1, 17);

  Event event({
    String organizingEntity = 'جامعة الاختبار',
    String purpose = 'ربط الباحثين بالتقنية',
    List<String> objectives = const ['تعلم', 'تواصل'],
    String targetAudience = 'الطلاب والباحثون',
    List<String> tracks = const ['ذكاء اصطناعي', 'أمن معلومات'],
    String country = 'السعودية',
    String city = 'الرياض',
    double? latitude = 24.7136,
    double? longitude = 46.6753,
  }) => Event(
    id: 'event-1',
    organizerId: 'organizer-1',
    title: 'فعالية اختبارية',
    description: 'وصف الفعالية',
    startsAt: startsAt,
    endsAt: endsAt,
    registrationClosesAt: DateTime.utc(2026, 4, 30),
    location: 'مركز المؤتمرات، شارع الجامعة',
    latitude: latitude,
    longitude: longitude,
    organizingEntity: organizingEntity,
    purpose: purpose,
    objectives: objectives,
    targetAudience: targetAudience,
    tracks: tracks,
    country: country,
    city: city,
    capacity: 120,
    status: 'draft',
    createdAt: createdAt,
  );

  test('يحفظ ويقرأ جميع بيانات FR-01 مع قوائم JSON نظيفة', () {
    final model = EventModel.fromEntity(
      event(
        objectives: const ['  تعلم  ', '', 'تواصل', 'تعلم'],
        tracks: const ['ذكاء اصطناعي', '  أمن معلومات '],
      ),
    );
    final map = model.toMap();
    final restored = EventModel.fromMap(map);

    expect(restored.organizingEntity, 'جامعة الاختبار');
    expect(restored.purpose, 'ربط الباحثين بالتقنية');
    expect(restored.objectives, ['تعلم', 'تواصل']);
    expect(restored.targetAudience, 'الطلاب والباحثون');
    expect(restored.tracks, ['ذكاء اصطناعي', 'أمن معلومات']);
    expect(restored.country, 'السعودية');
    expect(restored.city, 'الرياض');
    expect(
      restored.displayLocation,
      'مركز المؤتمرات، شارع الجامعة، الرياض، السعودية',
    );
    expect(restored.location, 'مركز المؤتمرات، شارع الجامعة');
    expect(restored.latitude, 24.7136);
    expect(restored.longitude, 46.6753);
    expect(map['objectives_json'], jsonEncode(['تعلم', 'تواصل']));
  });

  test('يقرأ سجلات SQLite القديمة دون إسقاط حقولها أو GPS', () {
    final legacyMap = EventModel.fromEntity(event()).toMap()
      ..remove('organizing_entity')
      ..remove('purpose')
      ..remove('objectives_json')
      ..remove('target_audience')
      ..remove('tracks_json')
      ..remove('country')
      ..remove('city');

    final restored = EventModel.fromMap(legacyMap);

    expect(restored.objectives, isEmpty);
    expect(restored.tracks, isEmpty);
    expect(restored.country, '');
    expect(restored.city, '');
    expect(restored.location, 'مركز المؤتمرات، شارع الجامعة');
    expect(restored.latitude, 24.7136);
    expect(restored.longitude, 46.6753);
  });

  test('يتجاهل JSON التالف والعناصر غير النصية دون تعطل استعادة الحدث', () {
    final map = EventModel.fromEntity(event()).toMap()
      ..['objectives_json'] = '{bad json'
      ..['tracks_json'] = jsonEncode(['مسار صالح', 4, null, '']);

    final restored = EventModel.fromMap(map);

    expect(restored.objectives, isEmpty);
    expect(restored.tracks, ['مسار صالح']);
  });

  test('يدعم مسح الإحداثيات صراحة دون التأثير في بقية بيانات الفعالية', () {
    final original = event();
    final edited = original.copyWith(
      clearCoordinates: true,
      city: 'جدة',
      location: 'قاعة جديدة',
    );

    expect(edited.latitude, isNull);
    expect(edited.longitude, isNull);
    expect(edited.city, 'جدة');
    expect(edited.organizingEntity, original.organizingEntity);
    expect(edited.objectives, original.objectives);
  });
}
