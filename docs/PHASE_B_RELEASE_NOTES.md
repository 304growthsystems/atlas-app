# Atlas Phase B release notes

## Delivered

Phase B delivers the artwork request, private exact-path upload reservation and
finalization, recovery and abandonment, trusted intake consumption, and
immutable version-history workflow. Organization authorization, assignment
checks, intake replay handling, and atomic intake consumption protect those
operations.

## Security restriction

The raw `record_placement_artwork_version` database recorder is an internal
composition primitive. Browser, anonymous, authenticated, and service-role
callers are not granted direct execution. Application callers must create
versions through trusted intake consumption, which derives authoritative
Storage bucket and object-path locators from finalized intake rows instead of
accepting those locators from the browser.

## Deferred limitations

- SVG is not selectable in the browser upload UI. The backend reservation
  contract can represent SVG, but Phase B does not sanitize SVG or safely
  render it inline.
- File trust is limited to the reserved size and normalized Storage MIME
  metadata. Phase B does not perform content-based MIME sniffing,
  antivirus/malware scanning, or cryptographic checksum verification.
- Abandonment is logical lifecycle cleanup only. Phase B does not physically
  delete abandoned or expired orphaned objects and does not schedule cleanup.
- Phase B does not generate signed downloads, previews, signed URLs, public
  URLs, or Storage listings.
- Request-revision, artwork approval, and print-ready transition UI remain
  deferred.
