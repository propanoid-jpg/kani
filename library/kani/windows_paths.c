// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT

// Bounded UTF-16 paths for an isolated namespace rooted at C:\.
// Compare code units directly, including unpaired surrogates.
#define KANI_PATH_UNITS 32
#define ERROR_FILE_NOT_FOUND 2u
#define ERROR_PATH_NOT_FOUND 3u
#define ERROR_ACCESS_DENIED 5u
#define ERROR_INVALID_NAME 123u

static int separator(uint16_t c) {
    return c == '\\' || c == '/';
}

static uint16_t fold_ascii(uint16_t c) {
    return c >= 'a' && c <= 'z' ? c - 'a' + 'A' : c;
}

static void push_unit(uint16_t *dst, unsigned *len, uint16_t unit) {
    __KANI_assert(*len < KANI_PATH_UNITS, "Win32 path model bound exceeded");
    dst[(*len)++] = unit;
}

// Strip extended prefixes for lookup only. Verbatim names with alternative
// separators or dot components require different normalization and are rejected.
static unsigned absolute_path(const uint16_t *path, uint16_t *dst, int lookup) {
    __KANI_assert(path != 0, "Win32 path must not be null");
    if (!*path) return 0;
    unsigned len = 0;
    int extended = path[0] == '\\' && (path[1] == '\\' || path[1] == '?') &&
                    path[2] == '?' && path[3] == '\\';
    int unc = separator(path[0]) && separator(path[1]);
    if (extended && lookup) {
        path += 4;
        unc = fold_ascii(path[0]) == 'U' && fold_ascii(path[1]) == 'N' &&
              fold_ascii(path[2]) == 'C' && path[3] == '\\';
        if (unc) path += 4;
        __KANI_assert(unc || (*path && path[1] == ':' && path[2] == '\\'),
                      "unsupported Win32 verbatim namespace");
    } else if (unc && !extended) {
        __KANI_assert(path[2] != '.', "unsupported Win32 device path");
        path += 2;
    }
    if (extended && !lookup) {
        // GetFullPathNameW preserves already verbatim paths.
    } else if (unc) {
        dst[len++] = '\\';
        dst[len++] = '\\';
    } else {
        uint16_t drive = 'C';
        if (path[1] == ':') {
            drive = fold_ascii(path[0]);
            __KANI_assert(drive >= 'A' && drive <= 'Z' && separator(path[2]),
                          "unsupported Win32 drive-relative path");
            path += 2;
        }
        dst[len++] = drive;
        dst[len++] = ':';
        dst[len++] = '\\';
        if (separator(*path)) ++path;
    }

    for (; *path; ++path) {
        uint16_t unit = *path;
        if (extended && lookup)
            __KANI_assert(unit != '/', "unsupported verbatim forward slash");
        if (!extended && unit == '/') unit = '\\';
        if (lookup || !extended) {
            __KANI_assert(unit != ':' && unit != '?' && unit != '*' && unit != '"' &&
                          unit != '<' && unit != '>' && unit != '|',
                          "unsupported Win32 path syntax");
            __KANI_assert(!((unit == '.' || unit == ' ') && (!path[1] || separator(path[1]))),
                          "unsupported Win32 trailing dot or space");
        }
        push_unit(dst, &len, lookup ? fold_ascii(unit) : unit);
    }
    dst[len] = 0;
    return len;
}

uint32_t __kani_win32_GetFullPathNameW(const uint16_t *path, uint32_t capacity,
                                        uint16_t *buffer, uint16_t **part) {
    uint16_t full[KANI_PATH_UNITS + 1];
    unsigned len = absolute_path(path, full, 0);
    if (!len) return fail_handle(ERROR_INVALID_NAME);
    if (capacity <= len) return len + 1;
    memcpy(buffer, full, (len + 1) * sizeof(uint16_t));
    if (part) {
        unsigned i = len;
        while (i && full[i - 1] != '\\') --i;
        *part = i == len ? 0 : buffer + i;
    }
    return len;
}
