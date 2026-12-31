# Household Visits

Offline household records (Hive + Provider) with a sync queue, retry with backoff and conflict resolution. The server is a mock stored on the device.

## Run

```
flutter create .
flutter pub get
flutter test
flutter run
```

## Camera setup

- Android: nothing to add. `image_picker` opens the system camera app, so the app declares no camera permission.
- iOS: after `flutter create .`, add this to `ios/Runner/Info.plist`. iOS then asks for permission on first use.

```
<key>NSCameraUsageDescription</key>
<string>Take photos during household visits.</string>
```

Use a real phone or an emulator with a camera.

## Photos

**Compression** (`lib/photo_compressor.dart`)
- Format JPEG, limit under 200,000 bytes.
- Qualities tried: 80, 65, 50, 35. Target sizes (shorter side, never upscaled): 1600, 1280, 1024, 800, 640, 480, 320 px.
- The first result under the limit is kept. If none fits, nothing is saved.

**Storage path**
- `<app documents directory>/visit_photos/<photoId>.jpg`
- Hive box `photos` records the relative path, because the documents directory can change (iOS).
- The camera's temporary original is deleted after compression.

**Sync**
- Each photo adds a `photo:<photoId>` item to the `sync_queue` box.
- It uploads after its household has synced, and waits while that household is in conflict.
- Uploads go to the mock server, which records the size only.

**Limitations**
- If Android closes the app while the camera is open, that photo is lost and must be retaken.
- Photos cannot be deleted one by one; they are removed with their household.

## Sync retry policy

Applies to household changes (add, edit, delete) and photo uploads.

**Algorithm** (`lib/retry_policy.dart`): after the Nth failed attempt, wait 2^N seconds.

| Attempt | Wait after failure |
|---|---|
| 1 | 2 s |
| 2 | 4 s |
| 3 | 8 s |
| 4 | 16 s |
| 5 | none, item is marked failed |

- The limit is 5 attempts in total, including the first.
- Each item keeps its own `attempts` and `nextRetryAt` in the queue, so delays survive an app restart.
- Saving another record or reconnecting does not skip an item's delay.
- No attempts are used while the app is offline. A version conflict does not count as a failure.
- After failure there are no automatic retries. Tapping Retry, editing the record or choosing "Keep Local" starts again from 0.
- Status icons: spinner while sending or waiting to retry, red cross when failed.
- `syncStatus` on the household model is worked out from the queue, so the two cannot disagree.
- No random jitter is added. A real server with many users should have it.

**Try it:** tap the bug icon (uploads now fail), add a household and watch the spinner. After about 30 seconds it shows a red cross. Tap the bug icon again, then Retry.

## Try a conflict

1. Add a household and wait for "Synced".
2. Turn the top switch off (offline).
3. Edit that household.
4. Open its menu and choose "Change on server (demo)".
5. Turn the switch on. A red icon appears; tap it.

## Conflict resolution

**Strategy: detect by version, let the user decide.**

- Each record stores `baseVersion`, the server version it was last based on.
- A conflict is a newer server version arriving while a local change is still queued, with different content.
- The record is flagged, the server copy is saved with it, and its queue item is held (not pushed).
- **Keep Local:** the local data is queued again on top of the new server version and overwrites it.
- **Accept Server:** the local record is replaced and the queued change is removed.
- Each decision is written to a local log.

**Trade-offs**

- No silent data loss (unlike last-write-wins), but the user has to act, and the record does not sync until then.
- The choice is for the whole record. If each side changed a different field, one change is still discarded. A field-level merge would avoid this but needs the original values and more code.
- The server must send an increasing `version`. Device clocks are not used because they can be wrong.
- The server can change between pull and push. To close this gap, the API should reject a push with an old `baseVersion` (HTTP 409), and the app should pull again.
- The log records which side was chosen, not the discarded data, so a choice cannot be undone.
