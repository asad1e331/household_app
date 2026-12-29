# Household Visits

Offline household records (Hive + Provider) with a sync queue, retry with backoff and conflict resolution. The server is a mock stored on the device.

## Run

```
flutter create .
flutter pub get
flutter test
flutter run
```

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
