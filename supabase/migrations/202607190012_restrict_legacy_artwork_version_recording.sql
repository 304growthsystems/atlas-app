-- The version recorder is now an internal implementation detail of trusted
-- intake consumption. Browser-authenticated callers must not supply asset
-- records or Storage locators directly.

revoke all on function public.record_placement_artwork_version(
  uuid,
  uuid,
  text,
  text,
  jsonb
) from public, anon, authenticated;
