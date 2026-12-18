import 'dart:io';
import 'dart:typed_data';
import 'package:image_picker/image_picker.dart';
import 'photo_picker_types.dart';

bool get localPhotoPickingSupported => Platform.isIOS || Platform.isAndroid;

Future<List<Uint8List>> pickTripPhotos({required int limit}) async {
  if (limit <= 0) return [];
  final picker = ImagePicker();
  try {
    final files = <XFile>[];
    if (limit == 1) {
      final file = await picker.pickImage(
        source: ImageSource.gallery,
        requestFullMetadata: false,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );
      if (file != null) files.add(file);
    } else {
      files.addAll(
        await picker.pickMultiImage(
          limit: limit,
          requestFullMetadata: false,
          maxWidth: 1920,
          maxHeight: 1920,
          imageQuality: 85,
        ),
      );
    }
    if (files.length > limit) {
      throw PhotoSelectionException('사진은 최대 $limit장까지 선택할 수 있어요.');
    }
    final result = <Uint8List>[];
    for (final file in files) {
      if (await file.length() > maxPhotoFileBytes) {
        throw const PhotoSelectionException('사진 한 장은 10MB 이하로 선택해 주세요.');
      }
      result.add(await file.readAsBytes());
    }
    return result;
  } on PhotoSelectionException {
    rethrow;
  } catch (_) {
    throw const PhotoSelectionException('사진을 불러오지 못했어요. 앨범 접근 권한을 확인해 주세요.');
  }
}
