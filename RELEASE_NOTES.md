# DiskScope v1.0.0-beta.1
Day 04 / 30 · poshoDEV

A native Apple Silicon storage explorer for macOS 14 or later. Select a folder or volume to map logical bytes, drill into a radial chart and review the largest files. Inspect developer projects, Git registrations, tool caches, local models and SHA-256 duplicate groups. Save a local recovery record or export an anonymized report.

## Beta limitations

- Smart Cleanup provides a review basket and exportable plans. File removal and worktree retirement are pending.
- The duplicate finder reached 716 MiB resident memory during real-volume validation. SHA-256 groups report logical redundancy.
- macOS permissions, configured exclusions, cloud placeholders and volume boundaries limit scan coverage.
- APFS clones and snapshots may share or retain blocks. Attributed bytes cannot predict exclusive physical recovery.
- The Apple Silicon application is ad-hoc signed. Developer ID signing and Apple notarization are pending.

Download the DMG and SHA256SUMS.txt into the same directory, then run:

~~~sh
shasum -a 256 -c SHA256SUMS.txt
~~~
