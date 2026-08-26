import { describe, expect, it, vi } from "vitest";
import {
  LOCAL_OWNER,
  LocalBootstrapError,
  ensureLocalOwner,
  requireLocalSupabaseUrl,
  resolveLocalSupabaseConfiguration,
  resolveLocalSupabaseConfigurationAsync,
  resolveLocalSupabaseRuntimeCredentials,
  safeCliError,
} from "./bootstrap-local-owner.mjs";

const user = { id: "10000000-0000-4000-8000-000000000001", user_metadata: {} };
const organization = {
  id: "20000000-0000-4000-8000-000000000001",
  name: LOCAL_OWNER.organizationName,
  status: "active",
  timezone: LOCAL_OWNER.timezone,
  timezone_confirmed: true,
};
const membership = {
  id: "30000000-0000-4000-8000-000000000001",
  organization_id: organization.id,
  user_id: user.id,
  role: "owner",
  status: "active",
  organization,
};
const profile = {
  id: user.id,
  display_name: LOCAL_OWNER.displayName,
  normalized_email: LOCAL_OWNER.email,
  active_organization_id: organization.id,
  status: "active",
};

function repositoryFixture(overrides: Record<string, unknown> = {}) {
  const state = {
    user,
    profile,
    memberships: [membership],
    namedOrganizations: [organization],
    ...overrides,
  };
  return {
    findAuthUserByEmail: vi.fn().mockResolvedValue(state.user),
    createAuthUser: vi.fn().mockResolvedValue(user),
    updateAuthUser: vi.fn().mockResolvedValue(user),
    signIn: vi.fn().mockResolvedValue(user),
    loadState: vi.fn().mockImplementation(async () => ({
      profile: state.profile,
      memberships: state.memberships,
      namedOrganizations: state.namedOrganizations,
    })),
    createOrganizationWithOwner: vi.fn().mockResolvedValue(organization.id),
    createOrganization: vi.fn().mockResolvedValue(organization),
    activateOrganization: vi.fn().mockImplementation(async (value) => ({ ...value, status: "active" })),
    ensureOwnerMembership: vi.fn().mockResolvedValue(membership),
    ensureProfile: vi.fn().mockResolvedValue(profile),
    ensureOrganizationTimezone: vi.fn().mockResolvedValue(organization),
    ensureDirectMailEntitlement: vi.fn().mockResolvedValue({ enabled: true }),
    verifyCurrentContext: vi.fn().mockResolvedValue({ profile, membership, organization }),
  };
}

describe("local Supabase guard", () => {
  it("refuses a remote Supabase URL before reading local status", () => {
    const getStatus = vi.fn();
    expect(() => resolveLocalSupabaseConfiguration({
      NODE_ENV: "test",
      NEXT_PUBLIC_SUPABASE_URL: "https://project.supabase.co",
    }, getStatus)).toThrow("Configured Supabase URL is not local. Refusing bootstrap.");
    expect(getStatus).not.toHaveBeenCalled();
  });

  it("accepts localhost on the expected port", () => {
    expect(requireLocalSupabaseUrl("http://localhost:54321")).toBe("http://localhost:54321");
    expect(resolveLocalSupabaseConfiguration({
      NODE_ENV: "test",
      NEXT_PUBLIC_SUPABASE_URL: "http://localhost:54321",
      NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: "local-publishable",
    }, () => ({
      API_URL: "http://127.0.0.1:54321",
      SERVICE_ROLE_KEY: "local-service-role",
    }))).toEqual({
      url: "http://localhost:54321",
      publishableKey: "local-publishable",
      serviceRoleKey: "local-service-role",
    });
  });

  it("accepts 127.0.0.1 on the expected port", () => {
    expect(requireLocalSupabaseUrl("http://127.0.0.1:54321/")).toBe("http://127.0.0.1:54321");
  });

  it("loads and health-checks async local runtime configuration", async () => {
    const getStatus = vi.fn().mockResolvedValue({
      PUBLISHABLE_KEY: "runtime-publishable",
      SERVICE_ROLE_KEY: "runtime-service-role",
    });
    const verifyHealth = vi.fn().mockResolvedValue(undefined);

    await expect(resolveLocalSupabaseConfigurationAsync({
      NODE_ENV: "test",
      NEXT_PUBLIC_SUPABASE_URL: "http://127.0.0.1:54321",
    }, getStatus, verifyHealth)).resolves.toEqual({
      url: "http://127.0.0.1:54321",
      publishableKey: "runtime-publishable",
      serviceRoleKey: "runtime-service-role",
    });
    expect(verifyHealth).toHaveBeenCalledWith("http://127.0.0.1:54321");
  });

  it("prefers generated runtime credentials without invoking local status", async () => {
    const getGeneratedSecrets = vi.fn().mockResolvedValue({
      PUBLISHABLE_KEY: "generated-publishable",
      SERVICE_ROLE_KEY: "generated-service-role",
    });
    const getStatus = vi.fn();

    await expect(resolveLocalSupabaseRuntimeCredentials(
      getGeneratedSecrets,
      getStatus,
    )).resolves.toEqual({
      PUBLISHABLE_KEY: "generated-publishable",
      SERVICE_ROLE_KEY: "generated-service-role",
    });
    expect(getStatus).not.toHaveBeenCalled();
  });

  it("falls back to captured local status when generated credentials are absent", async () => {
    const getGeneratedSecrets = vi.fn().mockRejectedValue(
      new LocalBootstrapError("Local Supabase runtime credentials are unavailable."),
    );
    const getStatus = vi.fn().mockReturnValue({
      PUBLISHABLE_KEY: "status-publishable",
      SERVICE_ROLE_KEY: "status-service-role",
    });

    await expect(resolveLocalSupabaseRuntimeCredentials(
      getGeneratedSecrets,
      getStatus,
    )).resolves.toEqual({
      PUBLISHABLE_KEY: "status-publishable",
      SERVICE_ROLE_KEY: "status-service-role",
    });
    expect(getStatus).toHaveBeenCalledOnce();
  });

  it("rejects remote async configuration before reading runtime secrets", async () => {
    const getStatus = vi.fn();
    const verifyHealth = vi.fn();

    await expect(resolveLocalSupabaseConfigurationAsync({
      NODE_ENV: "test",
      NEXT_PUBLIC_SUPABASE_URL: "https://project.supabase.co",
    }, getStatus, verifyHealth)).rejects.toThrow(
      "Configured Supabase URL is not local. Refusing bootstrap.",
    );
    expect(getStatus).not.toHaveBeenCalled();
    expect(verifyHealth).not.toHaveBeenCalled();
  });

  it("rejects the wrong local port", () => {
    expect(() => requireLocalSupabaseUrl("http://127.0.0.1:54322"))
      .toThrow("Configured Supabase URL is not local. Refusing bootstrap.");
  });

  it("rejects malformed or missing configuration", () => {
    expect(() => requireLocalSupabaseUrl("not a URL"))
      .toThrow("Configured Supabase URL is malformed. Refusing bootstrap.");
    expect(() => requireLocalSupabaseUrl(undefined))
      .toThrow("Configured Supabase URL is malformed. Refusing bootstrap.");
  });
});

describe("Owner bootstrap idempotency", () => {
  it("reuses an existing Auth user", async () => {
    const repository = repositoryFixture();
    await ensureLocalOwner(repository);
    expect(repository.createAuthUser).not.toHaveBeenCalled();
    expect(repository.updateAuthUser).toHaveBeenCalledWith(user, LOCAL_OWNER);
  });

  it("provisions an explicit Owner identity instead of the developer default", async () => {
    const explicitIdentity = Object.freeze({
      email: "explicit-owner@atlas-local.test",
      password: "ExplicitLocalOwner!2026",
      organizationName: "Explicit Local Organization",
      displayName: "Explicit Local Owner",
      timezone: "America/Chicago",
    });
    const acceptanceOrganization = {
      ...organization,
      name: explicitIdentity.organizationName,
      timezone: explicitIdentity.timezone,
    };
    const acceptanceMembership = {
      ...membership,
      organization: acceptanceOrganization,
    };
    const acceptanceProfile = {
      ...profile,
      display_name: explicitIdentity.displayName,
      normalized_email: explicitIdentity.email,
    };
    const repository = repositoryFixture({
      profile: acceptanceProfile,
      memberships: [acceptanceMembership],
      namedOrganizations: [acceptanceOrganization],
    });
    await ensureLocalOwner(repository, explicitIdentity);

    expect(repository.findAuthUserByEmail)
      .toHaveBeenCalledWith(explicitIdentity.email);
    expect(repository.updateAuthUser)
      .toHaveBeenCalledWith(user, explicitIdentity);
    expect(repository.signIn).toHaveBeenCalledWith(explicitIdentity);
    expect(repository.verifyCurrentContext).toHaveBeenCalledWith(
      user.id,
      acceptanceOrganization.id,
      explicitIdentity.organizationName,
    );
  });

  it("explicitly provisions Direct Mail for the disposable local Organization", async () => {
    const repository = repositoryFixture();
    await ensureLocalOwner(repository);
    expect(repository.ensureDirectMailEntitlement).toHaveBeenCalledOnce();
    expect(repository.ensureDirectMailEntitlement).toHaveBeenCalledWith(organization.id);
  });

  it("leaves an existing Profile intact", async () => {
    const repository = repositoryFixture();
    await ensureLocalOwner(repository);
    expect(repository.ensureProfile).not.toHaveBeenCalled();
    expect(repository.createOrganization).not.toHaveBeenCalled();
  });

  it("reuses an existing Organization", async () => {
    const repository = repositoryFixture({ profile: null, memberships: [] });
    await ensureLocalOwner(repository);
    expect(repository.createOrganization).not.toHaveBeenCalled();
    expect(repository.createOrganizationWithOwner).not.toHaveBeenCalled();
  });

  it("reuses an existing Membership without creating another organization", async () => {
    const repository = repositoryFixture();
    await ensureLocalOwner(repository);
    expect(repository.ensureOwnerMembership).not.toHaveBeenCalled();
    expect(repository.createOrganizationWithOwner).not.toHaveBeenCalled();
  });

  it("repairs the active Organization pointer through the Profile", async () => {
    const wrongProfile = { ...profile, active_organization_id: null };
    const repository = repositoryFixture({ profile: wrongProfile });
    await ensureLocalOwner(repository);
    expect(repository.ensureProfile).toHaveBeenCalledWith(user.id, organization.id, wrongProfile, LOCAL_OWNER);
  });

  it("does not insert a duplicate Owner Membership", async () => {
    const repository = repositoryFixture();
    await ensureLocalOwner(repository);
    expect(repository.ensureOwnerMembership).not.toHaveBeenCalled();
  });

  it("repairs an existing inactive non-Owner Membership instead of inserting another", async () => {
    const existingMembership = { ...membership, role: "salesperson", status: "archived" };
    const repository = repositoryFixture({ memberships: [existingMembership] });
    await ensureLocalOwner(repository);
    expect(repository.ensureOwnerMembership).toHaveBeenCalledWith(
      user.id,
      organization.id,
      existingMembership,
    );
  });

  it("uses trusted onboarding for a pristine Auth-only user", async () => {
    const repository = repositoryFixture({ profile: null, memberships: [], namedOrganizations: [] });
    repository.loadState
      .mockResolvedValueOnce({ profile: null, memberships: [], namedOrganizations: [] })
      .mockResolvedValue({ profile, memberships: [membership], namedOrganizations: [organization] });
    await ensureLocalOwner(repository);
    expect(repository.createOrganizationWithOwner).toHaveBeenCalledWith(
      LOCAL_OWNER.organizationName,
      LOCAL_OWNER.timezone,
    );
    expect(repository.createOrganization).not.toHaveBeenCalled();
  });

  it("repairs an existing unconfirmed local Organization", async () => {
    const unconfirmed = { ...organization, timezone_confirmed: false };
    const repository = repositoryFixture({
      memberships: [{ ...membership, organization: unconfirmed }],
      namedOrganizations: [unconfirmed],
    });

    await ensureLocalOwner(repository);

    expect(repository.ensureOrganizationTimezone).toHaveBeenCalledWith(
      unconfirmed,
      LOCAL_OWNER.timezone,
    );
  });
});

describe("safe CLI errors", () => {
  it("does not expose arbitrary error details or the local password", () => {
    const unsafe = new Error(`request failed with ${LOCAL_OWNER.password}`);
    expect(safeCliError(unsafe)).toBe("Local Owner bootstrap failed unexpectedly.");
    expect(safeCliError(unsafe)).not.toContain(LOCAL_OWNER.password);
    expect(safeCliError(new LocalBootstrapError("Local Supabase is not running.")))
      .toBe("Local Supabase is not running.");
  });
});
