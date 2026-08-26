import { spawnSync } from "node:child_process";
import { readdir, readFile } from "node:fs/promises";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { createClient } from "@supabase/supabase-js";

/**
 * @typedef {Readonly<{
 *   email: string,
 *   password: string,
 *   organizationName: string,
 *   displayName: string,
 *   timezone: string,
 * }>} LocalOwnerIdentity
 */

export const LOCAL_OWNER = Object.freeze({
  email: "owner@example.com",
  password: "AtlasDev123!",
  organizationName: "304 Growth Systems",
  displayName: "Atlas Owner",
  timezone: "America/New_York",
});

const LOCAL_SUPABASE_PORT = "54321";
const LOCAL_SUPABASE_HOSTS = new Set(["127.0.0.1", "localhost"]);

export class LocalBootstrapError extends Error {
  constructor(message) {
    super(message);
    this.name = "LocalBootstrapError";
  }
}

export function requireLocalSupabaseUrl(value) {
  let url;
  try {
    url = new URL(value);
  } catch {
    throw new LocalBootstrapError("Configured Supabase URL is malformed. Refusing bootstrap.");
  }

  if (
    url.protocol !== "http:"
    || !LOCAL_SUPABASE_HOSTS.has(url.hostname.toLowerCase())
    || url.port !== LOCAL_SUPABASE_PORT
    || url.username
    || url.password
    || url.pathname !== "/"
    || url.search
    || url.hash
  ) {
    throw new LocalBootstrapError("Configured Supabase URL is not local. Refusing bootstrap.");
  }

  return url.origin;
}

function readLocalSupabaseStatus() {
  const cli = process.platform === "win32" ? "npx.cmd" : "npx";
  const command = process.platform === "win32" ? (process.env.ComSpec ?? "cmd.exe") : cli;
  const args = process.platform === "win32"
    ? ["/d", "/s", "/c", cli, "supabase", "status", "-o", "json"]
    : ["supabase", "status", "-o", "json"];
  const result = spawnSync(command, args, { encoding: "utf8", windowsHide: true });

  if (result.status !== 0) {
    throw new LocalBootstrapError("Local Supabase is not running.");
  }

  try {
    return JSON.parse(result.stdout);
  } catch {
    throw new LocalBootstrapError("Local Supabase status is unavailable.");
  }
}

async function readLocalGeneratedSecrets() {
  try {
    const secretsRoot = fileURLToPath(new URL(
      "../supabase/.temp/start-secrets/",
      import.meta.url,
    ));
    const entries = await readdir(secretsRoot, { withFileTypes: true });
    const edgeDirectories = entries.filter(
      (entry) => entry.isDirectory()
        && entry.name.startsWith("supabase_edge_runtime_"),
    );
    if (edgeDirectories.length !== 1) throw new Error("invalid local secret set");
    const contents = await readFile(resolve(
      secretsRoot,
      edgeDirectories[0].name,
      "env",
      "docker.env",
    ), "utf8");
    if (contents.length > 1024 * 1024) throw new Error("invalid local secret set");

    /** @type {Record<string, string>} */
    const values = {};
    for (const line of contents.split(/\r?\n/u)) {
      if (!line || line.startsWith("#")) continue;
      const separator = line.indexOf("=");
      if (separator <= 0) throw new Error("invalid local secret set");
      const key = line.slice(0, separator);
      if (Object.hasOwn(values, key)) throw new Error("invalid local secret set");
      values[key] = line.slice(separator + 1);
    }
    return {
      PUBLISHABLE_KEY: values.SUPABASE_INTERNAL_PUBLISHABLE_KEY
        ?? values.SUPABASE_ANON_KEY,
      SERVICE_ROLE_KEY: values.SUPABASE_SERVICE_ROLE_KEY,
    };
  } catch {
    throw new LocalBootstrapError("Local Supabase runtime credentials are unavailable.");
  }
}

export async function resolveLocalSupabaseRuntimeCredentials(
  getGeneratedSecrets = readLocalGeneratedSecrets,
  getStatus = readLocalSupabaseStatus,
) {
  try {
    return await getGeneratedSecrets();
  } catch (error) {
    if (!(error instanceof LocalBootstrapError)) throw error;
  }
  return getStatus();
}

async function verifyLocalSupabaseHealth(url) {
  try {
    const response = await fetch(`${url}/auth/v1/health`, {
      signal: AbortSignal.timeout(5_000),
    });
    if (!response.ok) throw new Error("local Auth unhealthy");
  } catch {
    throw new LocalBootstrapError("Local Supabase is not running.");
  }
}

function configurationFromStatus(env, status) {
  const configuredUrl = requireLocalSupabaseUrl(env.NEXT_PUBLIC_SUPABASE_URL);
  const statusUrl = status.API_URL ?? status.api_url;
  requireLocalSupabaseUrl(statusUrl);

  const publishableKey = env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY
    ?? status.PUBLISHABLE_KEY
    ?? status.ANON_KEY
    ?? status.anon_key;
  const serviceRoleKey = env.SUPABASE_SERVICE_ROLE_KEY
    ?? status.SERVICE_ROLE_KEY
    ?? status.SECRET_KEY
    ?? status.service_role_key;

  if (!publishableKey || !serviceRoleKey) {
    throw new LocalBootstrapError("Local Supabase administrative credentials are unavailable.");
  }

  return { url: configuredUrl, publishableKey, serviceRoleKey };
}

export function resolveLocalSupabaseConfiguration(env = process.env, getStatus = readLocalSupabaseStatus) {
  // This guard deliberately runs before the CLI or any network/database operation.
  requireLocalSupabaseUrl(env.NEXT_PUBLIC_SUPABASE_URL);
  const status = getStatus();
  return configurationFromStatus(env, status);
}

export async function resolveLocalSupabaseConfigurationAsync(
  env = process.env,
  getStatus = resolveLocalSupabaseRuntimeCredentials,
  verifyHealth = verifyLocalSupabaseHealth,
) {
  requireLocalSupabaseUrl(env.NEXT_PUBLIC_SUPABASE_URL);
  const status = {
    ...await getStatus(),
    API_URL: env.NEXT_PUBLIC_SUPABASE_URL,
  };
  const config = configurationFromStatus(env, status);
  await verifyHealth(config.url);
  return config;
}

function operationFailure(message) {
  return new LocalBootstrapError(message);
}

function sqlLiteral(value) {
  return `'${String(value).replaceAll("'", "''")}'`;
}

function requireUuid(value, message) {
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/iu.test(value)) {
    throw operationFailure(message);
  }
  return value;
}

export function createLocalDatabaseQuery(container = "supabase_db_atlas-app") {
  if (!/^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,127}$/u.test(container)) {
    throw operationFailure("Local Supabase database container configuration is invalid.");
  }

  return async (sql, message) => {
    const result = spawnSync(
      "docker",
      ["exec", "-i", container, "psql", "-U", "postgres", "-d", "postgres", "-v", "ON_ERROR_STOP=1", "-Atq"],
      { input: sql, encoding: "utf8", windowsHide: true, maxBuffer: 1024 * 1024 },
    );
    if (result.status !== 0) throw operationFailure(message);
    const output = result.stdout.trim();
    if (!output) return null;
    try {
      return JSON.parse(output);
    } catch {
      throw operationFailure(message);
    }
  };
}

async function requireData(promise, message) {
  const { data, error } = await promise;
  if (error) {
    const code = typeof error.code === "string" && /^[A-Z0-9_]{1,32}$/u.test(error.code)
      ? ` (${error.code})`
      : "";
    throw operationFailure(`${message}${code}`);
  }
  return data;
}

export function createBootstrapRepository({ adminClient, userClient, queryDatabase }) {
  return {
    async findAuthUserByEmail(email) {
      const normalizedEmail = email.toLowerCase();
      const matches = [];
      for (let page = 1; ; page += 1) {
        const data = await requireData(
          adminClient.auth.admin.listUsers({ page, perPage: 1000 }),
          "Unable to inspect local Auth users.",
        );
        const users = data.users ?? [];
        matches.push(...users.filter((user) => user.email?.toLowerCase() === normalizedEmail));
        if (users.length < 1000) break;
      }
      if (matches.length > 1) throw operationFailure("Multiple local Auth users have the Owner email.");
      return matches[0] ?? null;
    },

    async createAuthUser(identity) {
      const data = await requireData(
        adminClient.auth.admin.createUser({
          email: identity.email,
          password: identity.password,
          email_confirm: true,
          user_metadata: { display_name: identity.displayName },
        }),
        "Unable to create the local Atlas Owner Auth user.",
      );
      if (!data.user) throw operationFailure("Unable to create the local Atlas Owner Auth user.");
      return data.user;
    },

    async updateAuthUser(user, identity) {
      const data = await requireData(
        adminClient.auth.admin.updateUserById(user.id, {
          password: identity.password,
          email_confirm: true,
          user_metadata: { ...user.user_metadata, display_name: identity.displayName },
        }),
        "Unable to repair the local Atlas Owner Auth user.",
      );
      if (!data.user) throw operationFailure("Unable to repair the local Atlas Owner Auth user.");
      return data.user;
    },

    async signIn(identity) {
      const data = await requireData(
        userClient.auth.signInWithPassword({ email: identity.email, password: identity.password }),
        "Unable to authenticate the local Atlas Owner.",
      );
      if (!data.session || !data.user) throw operationFailure("Unable to authenticate the local Atlas Owner.");
      return data.user;
    },

    async loadState(userId, organizationName) {
      requireUuid(userId, "The local Atlas Owner Auth identifier is invalid.");
      return queryDatabase(`
        select pg_catalog.json_build_object(
          'profile', (
            select pg_catalog.row_to_json(profile_row)
            from (
              select id, display_name, normalized_email, active_organization_id, status
              from public.profiles where id=${sqlLiteral(userId)}::uuid
            ) as profile_row
          ),
          'memberships', coalesce((
            select pg_catalog.json_agg(pg_catalog.row_to_json(membership_row))
            from (
              select m.id, m.organization_id, m.user_id, m.role, m.status,
                pg_catalog.json_build_object('id',o.id,'name',o.name,'status',o.status) as organization
              from public.organization_memberships as m
              join public.organizations as o on o.id=m.organization_id
              where m.user_id=${sqlLiteral(userId)}::uuid
              order by m.joined_at, m.id
            ) as membership_row
          ), '[]'::json),
          'namedOrganizations', coalesce((
            select pg_catalog.json_agg(pg_catalog.row_to_json(organization_row))
            from (
              select id, name, status, timezone, timezone_confirmed, created_at
              from public.organizations
              where name=${sqlLiteral(organizationName)} order by created_at, id
            ) as organization_row
          ), '[]'::json)
        )::text;
      `, "Unable to inspect local Atlas application records.");
    },

    async createOrganizationWithOwner(organizationName, timezone) {
      const data = await requireData(
        userClient.rpc("create_organization_with_owner_and_timezone", {
          org_name: organizationName,
          org_timezone: timezone,
        }),
        "Unable to create the local Atlas Organization through onboarding.",
      );
      if (!data) throw operationFailure("Unable to create the local Atlas Organization through onboarding.");
      return data;
    },

    async createOrganization(organizationName, timezone) {
      return queryDatabase(`
        with inserted as (
          insert into public.organizations(name,timezone,timezone_confirmed)
          values(${sqlLiteral(organizationName)},${sqlLiteral(timezone)},true)
          returning id,name,status
        ) select pg_catalog.row_to_json(inserted)::text from inserted;
      `, "Unable to create the local Atlas Organization.");
    },

    async activateOrganization(organization) {
      if (organization.status === "active") return organization;
      requireUuid(organization.id, "The local Atlas Organization identifier is invalid.");
      return queryDatabase(`
        with updated as (
          update public.organizations set status='active'
          where id=${sqlLiteral(organization.id)}::uuid returning id,name,status
        ) select pg_catalog.row_to_json(updated)::text from updated;
      `, "Unable to activate the local Atlas Organization.");
    },

    async ensureOrganizationTimezone(organization, timezone) {
      if (organization.timezone === timezone && organization.timezone_confirmed === true) {
        return organization;
      }
      requireUuid(organization.id, "The local Atlas Organization identifier is invalid.");
      if (organization.timezone !== timezone) {
        await queryDatabase(`
          update public.organizations set timezone=${sqlLiteral(timezone)}
          where id=${sqlLiteral(organization.id)}::uuid;
          select '{"updated":true}'::json::text;
        `, "Unable to configure the local Atlas Organization timezone.");
      }
      return queryDatabase(`
        with updated as (
          update public.organizations set timezone_confirmed=true
          where id=${sqlLiteral(organization.id)}::uuid
          returning id,name,status,timezone,timezone_confirmed
        ) select pg_catalog.row_to_json(updated)::text from updated;
      `, "Unable to confirm the local Atlas Organization timezone.");
    },

    async ensureDirectMailEntitlement(organizationId) {
      requireUuid(organizationId, "The local Atlas Organization identifier is invalid.");
      return queryDatabase(`
        with changed as (
          insert into public.organization_direct_mail_entitlements(
            organization_id, enabled
          ) values (${sqlLiteral(organizationId)}::uuid, true)
          on conflict(organization_id) do update set
            enabled=true,
            updated_at=pg_catalog.now()
          returning enabled
        ) select pg_catalog.row_to_json(changed)::text from changed;
      `, "Unable to provision Direct Mail for the local Atlas Organization.");
    },

    async ensureOwnerMembership(userId, organizationId, membership) {
      if (membership?.role === "owner" && membership.status === "active") return membership;
      requireUuid(userId, "The local Atlas Owner Auth identifier is invalid.");
      requireUuid(organizationId, "The local Atlas Organization identifier is invalid.");
      if (membership) requireUuid(membership.id, "The local Atlas Owner Membership identifier is invalid.");
      const mutation = membership
        ? `update public.organization_memberships set role='owner',status='active' where id=${sqlLiteral(membership.id)}::uuid`
        : `insert into public.organization_memberships(organization_id,user_id,role,status) values(${sqlLiteral(organizationId)}::uuid,${sqlLiteral(userId)}::uuid,'owner','active')`;
      return queryDatabase(`
        with changed as (
          ${mutation}
          returning id,organization_id,user_id,role,status
        ) select pg_catalog.row_to_json(changed)::text from changed;
      `, "Unable to create or repair the local Atlas Owner Membership.");
    },

    async ensureProfile(userId, organizationId, profile, identity) {
      requireUuid(userId, "The local Atlas Owner Auth identifier is invalid.");
      requireUuid(organizationId, "The local Atlas Organization identifier is invalid.");
      const desired = {
        id: userId,
        display_name: identity.displayName,
        normalized_email: identity.email.toLowerCase(),
        active_organization_id: organizationId,
        status: "active",
      };
      if (
        profile?.display_name === desired.display_name
        && profile.normalized_email === desired.normalized_email
        && profile.active_organization_id === desired.active_organization_id
        && profile.status === desired.status
      ) return profile;
      return queryDatabase(`
        with changed as (
          insert into public.profiles(id,display_name,normalized_email,active_organization_id,status)
          values(
            ${sqlLiteral(desired.id)}::uuid,
            ${sqlLiteral(desired.display_name)},
            ${sqlLiteral(desired.normalized_email)},
            ${sqlLiteral(desired.active_organization_id)}::uuid,
            'active'
          )
          on conflict(id) do update set
            display_name=excluded.display_name,
            normalized_email=excluded.normalized_email,
            active_organization_id=excluded.active_organization_id,
            status=excluded.status
          returning id,display_name,normalized_email,active_organization_id,status
        ) select pg_catalog.row_to_json(changed)::text from changed;
      `, "Unable to create or repair the local Atlas Owner Profile.");
    },

    async verifyCurrentContext(userId, organizationId, organizationName) {
      const authData = await requireData(
        userClient.auth.getUser(),
        "Unable to verify the local Atlas Owner Auth session.",
      );
      if (authData.user?.id !== userId) throw operationFailure("Local Atlas Owner Auth verification failed.");

      const profile = await requireData(
        userClient.from("profiles").select("active_organization_id,status").eq("id", userId).maybeSingle(),
        "Unable to resolve the Atlas current Profile context.",
      );
      if (profile?.status !== "active" || profile.active_organization_id !== organizationId) {
        throw operationFailure("Atlas current Profile context did not resolve.");
      }

      // Keep this projection aligned with lib/auth.ts:getCurrentContext.
      const memberships = await requireData(
        userClient.rpc("get_current_membership_context"),
        "Unable to resolve the Atlas current Membership context.",
      );
      const membership = memberships.length === 1 ? memberships[0] : null;
      const organization = membership ? {
        id: membership.organization_id,
        name: membership.organization_name,
        status: "active",
      } : null;
      if (membership?.membership_role !== "owner"
        || membership.organization_id !== organizationId
        || organization?.name !== organizationName) {
        throw operationFailure("Atlas current workspace context did not resolve.");
      }

      return { profile, membership, organization };
    },
  };
}

function selectOrganization(state, organizationName) {
  const matchingMembership = state.memberships.find(
    (membership) => membership.organization?.name === organizationName,
  );
  if (matchingMembership) return matchingMembership.organization;

  const activeProfileOrganization = state.namedOrganizations.find(
    (organization) => organization.id === state.profile?.active_organization_id,
  );
  return activeProfileOrganization ?? state.namedOrganizations[0] ?? null;
}

function profileIsReady(profile, userId, organizationId, identity) {
  return profile?.id === userId
    && profile.display_name === identity.displayName
    && profile.normalized_email === identity.email.toLowerCase()
    && profile.active_organization_id === organizationId
    && profile.status === "active";
}

/** @param {LocalOwnerIdentity} [identity] */
export async function ensureLocalOwner(repository, identity = LOCAL_OWNER) {
  const existingUser = await repository.findAuthUserByEmail(identity.email);
  const user = existingUser
    ? await repository.updateAuthUser(existingUser, identity)
    : await repository.createAuthUser(identity);
  const signedInUser = await repository.signIn(identity);
  if (signedInUser.id !== user.id) throw operationFailure("Local Atlas Owner Auth verification failed.");

  let state = await repository.loadState(user.id, identity.organizationName);
  let organization = selectOrganization(state, identity.organizationName);

  if (!organization) {
    const hasActiveWorkspace = state.memberships.some(
      (membership) => membership.status === "active" && membership.organization?.status === "active",
    );
    if (hasActiveWorkspace) {
      organization = await repository.createOrganization(
        identity.organizationName,
        identity.timezone,
      );
    } else {
      const organizationId = await repository.createOrganizationWithOwner(
        identity.organizationName,
        identity.timezone,
      );
      state = await repository.loadState(user.id, identity.organizationName);
      organization = state.namedOrganizations.find((candidate) => candidate.id === organizationId) ?? null;
      if (!organization) throw operationFailure("Unable to resolve the created local Atlas Organization.");
    }
  }

  if (organization.status !== "active") {
    organization = await repository.activateOrganization(organization);
  }
  state = await repository.loadState(user.id, identity.organizationName);
  const membership = state.memberships.find(
    (candidate) => candidate.organization_id === organization.id,
  );
  if (membership?.role !== "owner" || membership.status !== "active") {
    await repository.ensureOwnerMembership(user.id, organization.id, membership);
  }
  if (!profileIsReady(state.profile, user.id, organization.id, identity)) {
    await repository.ensureProfile(user.id, organization.id, state.profile, identity);
  }
  await repository.ensureOrganizationTimezone(organization, identity.timezone);
  await repository.ensureDirectMailEntitlement(organization.id);
  await repository.verifyCurrentContext(user.id, organization.id, identity.organizationName);

  return {
    userId: user.id,
    organizationId: organization.id,
    authUserCreated: !existingUser,
  };
}

export function safeCliError(error) {
  return error instanceof LocalBootstrapError
    ? error.message
    : "Local Owner bootstrap failed unexpectedly.";
}

/** @param {LocalOwnerIdentity} [identity] */
export async function runLocalOwnerBootstrap(
  env = process.env,
  getStatus,
  identity = LOCAL_OWNER,
) {
  const config = getStatus
    ? resolveLocalSupabaseConfiguration(env, getStatus)
    : await resolveLocalSupabaseConfigurationAsync(env);
  const clientOptions = {
    auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
  };
  const adminClient = createClient(config.url, config.serviceRoleKey, clientOptions);
  const userClient = createClient(config.url, config.publishableKey, clientOptions);
  const queryDatabase = createLocalDatabaseQuery();
  const repository = createBootstrapRepository({ adminClient, userClient, queryDatabase });
  return ensureLocalOwner(repository, identity);
}

async function main() {
  try {
    await runLocalOwnerBootstrap();
    console.log(`Atlas local Owner ready.\n\nURL: http://127.0.0.1:3001/login\nEmail: ${LOCAL_OWNER.email}\nOrganization: ${LOCAL_OWNER.organizationName}\nRole: Owner`);
  } catch (error) {
    console.error(safeCliError(error));
    process.exitCode = 1;
  }
}

if (process.argv[1] && fileURLToPath(import.meta.url) === resolve(process.argv[1])) {
  await main();
}
