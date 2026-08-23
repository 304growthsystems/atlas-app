import Link from "next/link";

import type { ClientRequestAttentionItem } from "@/lib/client-requests";

export function ClientRequestAttentionSection({ rows, available = true }: {
  rows: ClientRequestAttentionItem[];
  available?: boolean;
}) {
  const truncated = rows[0]?.isTruncated ?? false;
  return (
    <section className="mt-5 rounded-2xl border border-cyan-200 bg-white p-5 shadow-sm">
      <div className="flex items-center justify-between gap-3">
        <div><p className="text-xs font-bold uppercase tracking-[0.14em] text-cyan-800">Client collaboration</p><h2 className="mt-1 text-xl font-black">Client Request Attention</h2></div>
        <span className="rounded-full bg-cyan-50 px-3 py-1 text-sm font-bold text-cyan-950">{truncated ? `${rows.length}+` : rows.length}</span>
      </div>
      {!available ? <p className="mt-3 rounded-lg border border-amber-200 bg-amber-50 p-3 text-sm text-amber-950">Client Request attention is unavailable. Do not rely on this section as a complete health signal.</p> : null}
      {available && truncated ? <p className="mt-3 rounded-lg border border-amber-200 bg-amber-50 p-3 text-sm text-amber-950">The bounded Request queue is incomplete. Do not rely on this section as a complete health signal.</p> : null}
      {available && rows.length === 0 ? <p className="mt-3 text-sm text-slate-600">No Client Request attention is visible in this bounded view.</p> : available ? (
        <ul className="mt-4 grid gap-3 lg:grid-cols-2">
          {rows.map((row) => (
            <li key={row.itemKey} className="rounded-xl border border-slate-200 p-4">
              <div className="flex flex-wrap gap-2"><span className={`rounded-full px-2 py-1 text-xs font-bold ${row.urgency === "urgent" ? "bg-rose-100 text-rose-800" : "bg-cyan-50 text-cyan-900"}`}>{row.urgency === "urgent" ? "Overdue" : row.queue === "waiting_on_client" ? "Waiting on Client" : "Human Review"}</span>{row.detailRedacted ? <span className="rounded-full bg-amber-100 px-2 py-1 text-xs font-bold text-amber-900">Restricted</span> : null}</div>
              <p className="mt-3 text-xs font-bold uppercase tracking-[0.12em] text-slate-500">{row.clientName}</p>
              <h3 className="mt-1 break-words font-black text-slate-950 [overflow-wrap:anywhere]">{row.title}</h3>
              <p className="mt-2 text-sm text-slate-600">{row.reason}</p>
              <Link href={`/client-requests/${row.itemKey}`} className="mt-4 inline-flex rounded-lg border border-slate-300 px-3 py-2 text-sm font-bold text-slate-950 hover:bg-slate-50">Open Client Request</Link>
            </li>
          ))}
        </ul>
      ) : null}
    </section>
  );
}
