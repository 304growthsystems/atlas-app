"use client";

import { useState } from "react";

import { loadTaskHistoryAction } from "@/app/task-read-actions";
import type { TaskHistoryEvent } from "@/lib/task-history";
import { formatUtcDateTime } from "@/lib/task-client-utils";

export function TaskHistory({ taskId }: { taskId: string }) {
  const [open, setOpen] = useState(false);
  const [loading, setLoading] = useState(false);
  const [loaded, setLoaded] = useState(false);
  const [events, setEvents] = useState<TaskHistoryEvent[]>([]);
  const [message, setMessage] = useState("");

  async function openHistory() {
    if (open) {
      setOpen(false);
      return;
    }
    setOpen(true);
    if (loaded || loading) return;
    setLoading(true);
    setMessage("");
    try {
      const result = await loadTaskHistoryAction({ taskId });
      if (!result.ok) {
        setMessage(result.message);
        return;
      }
      setEvents(result.events);
      setLoaded(true);
    } catch {
      setMessage("Task history could not be loaded.");
    } finally {
      setLoading(false);
    }
  }

  return (
    <section className="mt-4 border-t border-slate-200 pt-4">
      <button
        type="button"
        aria-expanded={open}
        onClick={() => { void openHistory(); }}
        className="rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-sm font-semibold"
      >
        {open ? "Hide History" : "View History"}
      </button>
      {open ? (
        <div className="mt-3">
          {loading ? <p role="status" className="text-sm text-slate-600">Loading task history...</p> : null}
          {message ? <p role="alert" className="text-sm text-rose-700">{message}</p> : null}
          {loaded && events.length === 0 ? (
            <p className="text-sm text-slate-600">No task history is available.</p>
          ) : null}
          {loaded && events.length > 0 ? (
            <ol className="space-y-3">
              {events.map((event, index) => (
                <li key={`${event.occurredAt}-${index}`} className="rounded-lg bg-slate-50 p-3 text-sm">
                  <p className="font-semibold text-slate-800">{event.summaryText}</p>
                  <p className="mt-1 text-slate-600">
                    {event.actorDisplayName} · {formatUtcDateTime(event.occurredAt)} UTC
                  </p>
                  {event.previousDisplayValue !== null || event.newDisplayValue !== null ? (
                    <p className="mt-1 text-slate-600">
                      {event.previousDisplayValue ?? "Hidden"} → {event.newDisplayValue ?? "Hidden"}
                    </p>
                  ) : null}
                </li>
              ))}
            </ol>
          ) : null}
          {loaded && events.length === 100 ? (
            <p className="mt-3 text-sm text-slate-600">Additional task history may exist.</p>
          ) : null}
        </div>
      ) : null}
    </section>
  );
}
