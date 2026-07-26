import "server-only";

import { createClient } from "@supabase/supabase-js";

export function createStorageAdminClient() {
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const serviceRoleKey = process.env.SUPABASE_SERVICE_ROLE_KEY;

  if (
    typeof url !== "string"
    || url.trim().length === 0
    || typeof serviceRoleKey !== "string"
    || serviceRoleKey.trim().length === 0
  ) {
    throw new Error("STORAGE_ADMIN_CONFIGURATION_MISSING");
  }

  return createClient(url, serviceRoleKey, {
    auth: {
      autoRefreshToken: false,
      detectSessionInUrl: false,
      persistSession: false,
    },
  });
}
