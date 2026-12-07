# exports-e1: measurements (raw evidence)

Written task by task; `docs/workflow/exports.md` (T10) summarizes it. Machine: macOS, Darwin 27.2, Godot `4.7.2.stable.official.ed1daf0bf`.
Everything here was run in this worktree or in a scratch clone, never in the main checkout. These are **development builds**, never release approval.

## T1: export templates (2026-12-07)

| Item | Value |
|---|---|
| Source | `https://github.com/godotengine/godot-builds/releases/download/4.7.2-stable/Godot_v4.7.2-stable_export_templates.tpz` (the non-mono archive) |
| Official hash file | `.../4.7.2-stable/SHA512-SUMS.txt` (5,682 bytes), fetched from the same release over HTTPS |
| Expected SHA-512 (from that file) | `ca4d71c4d7b81dfc15d1a98baa07534aa95b03fdda78a0075b06672e1648d2e5f40980c9adc28d23e1b92e732ee7bf3461997aa804af74ec2fcd7a93ccb84079` |
| Actual SHA-512 (`shasum -a 512`) | `ca4d71c4d7b81dfc15d1a98baa07534aa95b03fdda78a0075b06672e1648d2e5f40980c9adc28d23e1b92e732ee7bf3461997aa804af74ec2fcd7a93ccb84079` |
| **Match** | **yes** (the two strings are identical) |
| Size | 1,281,349,702 bytes, equal to the size read from the HTTP HEAD request before downloading |
| Download time | 41 s (`curl`, one connection) |
| Unpack | 9 s into a separate empty scratch directory (`unzip -q`); layout is a single `templates/` folder (35 files, 1.9 GiB unpacked) holding `version.txt` and the macOS, Web (including `web_nothreads_*`), Windows, Linux, Android and iOS templates |
| `version.txt` | `4.7.2.stable` (matches the folder name Godot expects) |
| Install | copied to `~/Library/Application Support/Godot/export_templates/4.7.2.stable/` in 1 s; 35 entries, 1.9 GiB; `macos.zip` 123,597,580 bytes, `web_nothreads_debug.zip` 10,232,720, `web_nothreads_release.zip` 10,245,903 |
| Repo | nothing from the download is in the repo (`git status` shows only this lane's own files) |

**Open item, scratch cleanup:** the plan says to delete the scratch download and extraction after the install. The `rm -rf` of
`<session scratchpad>/tpl-download` (the `.tpz`, 1.2 GiB) and `<session scratchpad>/tpl-extract` (1.9 GiB) was **denied by the permission system**, and I did
not look for another way to delete them. They are outside the repo, in the session scratchpad, and can be removed by the owner. The installed templates
are complete and verified, so nothing else depends on them.

Note on the Web preset: `variant/thread_support=false` selects the `web_nothreads_*.zip` templates, which are present.
