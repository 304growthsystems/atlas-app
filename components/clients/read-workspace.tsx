import Link from "next/link";

type BreadcrumbItem = { label: string; href?: string };

export function Breadcrumbs({ items }: { items: BreadcrumbItem[] }) {
  return (
    <nav aria-label="Breadcrumb">
      <ol className="flex min-w-0 flex-wrap items-center gap-2 text-sm text-slate-600">
        {items.map((item, index) => (
          <li key={`${item.label}-${index}`} className="flex min-w-0 items-center gap-2">
            {index > 0 ? <span aria-hidden="true">/</span> : null}
            {item.href ? (
              <Link className="break-words font-semibold text-red-700 hover:underline [overflow-wrap:anywhere]" href={item.href}>
                {item.label}
              </Link>
            ) : (
              <span aria-current="page" className="break-words font-semibold text-slate-900 [overflow-wrap:anywhere]">
                {item.label}
              </span>
            )}
          </li>
        ))}
      </ol>
    </nav>
  );
}

export function StatusBadge({ value, warning = false }: {
  value: string;
  warning?: boolean;
}) {
  const label = value.replaceAll("_", " ");
  return (
    <span className={[
      "inline-flex max-w-full rounded-full px-2.5 py-1 text-xs font-bold capitalize",
      warning
        ? "bg-amber-100 text-amber-900"
        : "bg-slate-100 text-slate-700",
    ].join(" ")}>
      {label}
    </span>
  );
}

export function ScopeNavigation<T extends string>({
  label,
  selected,
  options,
}: {
  label: string;
  selected: T;
  options: Array<{ value: T; label: string; href: string }>;
}) {
  return (
    <nav aria-label={label} className="flex flex-wrap gap-2">
      {options.map((option) => (
        <Link
          key={option.value}
          href={option.href}
          aria-current={selected === option.value ? "page" : undefined}
          className={[
            "rounded-lg border px-3 py-1.5 text-sm font-semibold",
            selected === option.value
              ? "border-slate-900 bg-slate-900 text-white"
              : "border-slate-300 bg-white text-slate-800 hover:bg-slate-50",
          ].join(" ")}
        >
          {option.label}
        </Link>
      ))}
    </nav>
  );
}

export function EmptyState({ children }: { children: React.ReactNode }) {
  return (
    <p className="rounded-xl border border-dashed border-slate-300 bg-slate-50 p-5 text-sm text-slate-600">
      {children}
    </p>
  );
}

export function formatDate(value: string | null): string {
  if (!value) return "Not recorded";
  const dateOnly = /^\d{4}-\d{2}-\d{2}$/.test(value);
  return new Intl.DateTimeFormat("en-US", {
    year: "numeric",
    month: "short",
    day: "numeric",
    ...(dateOnly ? { timeZone: "UTC" } : {}),
  }).format(new Date(dateOnly ? `${value}T00:00:00Z` : value));
}

export function formatDateTime(value: string): string {
  return new Intl.DateTimeFormat("en-US", {
    year: "numeric",
    month: "short",
    day: "numeric",
    hour: "numeric",
    minute: "2-digit",
  }).format(new Date(value));
}
