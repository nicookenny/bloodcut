#ifndef BC_UPDATER_H
#define BC_UPDATER_H

#include <stdint.h>
#include <stddef.h>

// Status codes for BloodCut native macOS auto-updater:
// 0 = Idle
// 1 = Checking
// 2 = Available (newer version ready in manifest)
// 3 = UpToDate
// 4 = Downloading (live progress 0.0..1.0)
// 5 = Verifying (streaming SHA-256 check)
// 6 = Installing (ditto extract + atomic .app swap + relaunch)
// 7 = ReadyToRelaunch
// 8 = Error

typedef struct {
    uint32_t status;
    uint32_t remote_build;
    uint32_t current_build;
    uint32_t auto_check;
    float progress;        // 0.0..1.0 while downloading
    int64_t bytes_done;
    int64_t bytes_total;
    int64_t size_bytes;
} BcUpdateSnapshot;

/// Initializes updater defaults (reads Info.plist version/feed & ~/.bloodcut/updater.json).
void bc_upd_init(void);

/// Reads the installed app's CFBundleShortVersionString (or "1.0.0" fallback).
uint32_t bc_upd_current_version(uint8_t *out_buf, size_t out_len);

/// Reads active feed URL (env > updater.json > Info.plist > local ~/.bloodcut/releases/latest.json).
uint32_t bc_upd_get_feed_url(uint8_t *out_buf, size_t out_len);

/// Persists feed URL, auto_check flag, and optional skipped version into ~/.bloodcut/updater.json.
void bc_upd_save_config(
    const uint8_t *feed_url, size_t feed_len,
    uint32_t auto_check,
    const uint8_t *skipped_ver, size_t skip_len
);

/// Reads persisted skipped version string (empty if none).
uint32_t bc_upd_get_skipped_version(uint8_t *out_buf, size_t out_len);

/// Starts an asynchronous non-blocking check against `feed_url` (supports https://, http://, file://, or path).
/// Pass empty `feed_url` to use the currently configured feed.
void bc_upd_check_async(const uint8_t *feed_url, size_t feed_len, uint32_t ignore_skipped);

/// Starts asynchronous download -> SHA-256 verification -> ditto extract -> atomic .app swap & relaunch!
void bc_upd_download_and_install_async(void);

/// Atomically returns 1 if updater status or progress changed since last call (0% idle CPU polling!).
uint32_t bc_upd_take_dirty(void);

/// Copies current numeric status, build numbers, and download progress into `out_snap`.
void bc_upd_get_snapshot(BcUpdateSnapshot *out_snap);

/// Reads string metadata fields from the latest check:
/// field: 0=remote_version, 1=title, 2=notes_newline_sep, 3=sha256, 4=published_at, 5=error_msg, 6=download_url
uint32_t bc_upd_get_field(uint32_t field, uint8_t *out_buf, size_t out_len);

#endif
