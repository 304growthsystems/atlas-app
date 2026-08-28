"use client";

import { useRef, useState } from "react";
import { useRouter } from "next/navigation";

import {
  enterClientActionNotificationAction,
  transitionClientActionNotificationAction,
} from "@/app/client-action-notification-actions";
import type {
  ClientActionNotification,
  ClientActionNotificationAction,
  ClientActionNotificationInbox,
} from "@/lib/client-action-notifications";

type Attempt = { fingerprint: string; operationId: string };

const FAILURE_MESSAGES = {
  CLIENT_ACTION_NOTIFICATION_INVALID_INPUT: "The notification action is invalid.",
  CLIENT_ACTION_NOTIFICATION_OPERATION_CONFLICT: "This action conflicts with an earlier attempt.",
  CLIENT_ACTION_NOTIFICATION_STALE_VERSION: "This notification changed. Refresh and try again.",
  CLIENT_ACTION_NOTIFICATION_INVALID_TRANSITION: "This notification action is no longer available.",
  NOT_AUTHORIZED: "This notification is no longer available.",
  CLIENT_ACTION_NOTIFICATION_COMMAND_FAILED: "The notification could not be updated.",
} as const;

function issuedLabel(value: string): string {
  return new Intl.DateTimeFormat("en-US", {
    dateStyle: "medium",
    timeStyle: "short",
    timeZone: "UTC",
  }).format(new Date(value)) + " UTC";
}

export function ClientActionNotificationInboxView({
  inbox,
}: {
  inbox: ClientActionNotificationInbox;
}) {
  const router = useRouter();
  const locks = useRef<Record<string, boolean>>({});
  const attempts = useRef<Record<string, Attempt | null>>({});
  const [items, setItems] = useState(inbox.items);
  const [pendingKey, setPendingKey] = useState<string | null>(null);
  const [messages, setMessages] = useState<Record<string, string>>({});

  async function transition(
    notification: ClientActionNotification,
    action: ClientActionNotificationAction,
  ) {
    const lockKey = `${notification.notificationKey}:${action}`;
    const fingerprint = JSON.stringify({
      notificationKey: notification.notificationKey,
      action,
      expectedVersion: notification.version,
    });
    const prior = attempts.current[lockKey];
    if (prior && prior.fingerprint !== fingerprint) locks.current[lockKey] = false;
    if (locks.current[lockKey]) return;
    const operationId = prior?.fingerprint === fingerprint
      ? prior.operationId : crypto.randomUUID();
    attempts.current[lockKey] = { fingerprint, operationId };
    locks.current[lockKey] = true;
    setPendingKey(notification.notificationKey);
    setMessages((current) => ({ ...current, [notification.notificationKey]: "" }));
    let terminal = false;
    try {
      const result = await transitionClientActionNotificationAction({
        notificationKey: notification.notificationKey,
        action,
        operationId,
        expectedVersion: notification.version,
      });
      if (!result.ok) {
        setMessages((current) => ({
          ...current,
          [notification.notificationKey]: FAILURE_MESSAGES[result.code],
        }));
        return;
      }
      terminal = true;
      if (result.notification.state === "dismissed") {
        setItems((current) => current.filter(
          (item) => item.notificationKey !== notification.notificationKey,
        ));
      } else {
        setItems((current) => current.map((item) => (
          item.notificationKey === notification.notificationKey
            ? { ...item, state: "read", version: result.notification.version }
            : item
        )));
      }
      router.refresh();
    } catch {
      setMessages((current) => ({
        ...current,
        [notification.notificationKey]: "The notification result could not be verified.",
      }));
    } finally {
      setPendingKey(null);
      if (!terminal) locks.current[lockKey] = false;
    }
  }

  async function open(notification: ClientActionNotification) {
    const lockKey = `${notification.notificationKey}:open`;
    if (locks.current[lockKey]) return;
    locks.current[lockKey] = true;
    setPendingKey(notification.notificationKey);
    setMessages((current) => ({ ...current, [notification.notificationKey]: "" }));
    let terminal = false;
    try {
      const result = await enterClientActionNotificationAction({
        notificationKey: notification.notificationKey,
      });
      if (!result.ok) {
        setMessages((current) => ({
          ...current, [notification.notificationKey]: result.message,
        }));
        return;
      }
      terminal = true;
      router.push(result.destination);
    } catch {
      setMessages((current) => ({
        ...current,
        [notification.notificationKey]: "This notification is no longer available.",
      }));
    } finally {
      setPendingKey(null);
      if (!terminal) locks.current[lockKey] = false;
    }
  }

  if (items.length === 0) {
    return (
      <section className="rounded-2xl border border-emerald-200 bg-emerald-50 p-6">
        <h2 className="text-lg font-bold text-emerald-950">No current notifications</h2>
        <p className="mt-2 max-w-3xl text-sm text-emerald-900">
          No unread or read action notifications are visible for this workspace.
          This inbox is awareness evidence, not a complete workflow-health claim.
        </p>
      </section>
    );
  }

  return (
    <div className="space-y-4">
      {inbox.isTruncated ? (
        <p className="rounded-xl border border-amber-200 bg-amber-50 px-4 py-3 text-sm font-semibold text-amber-950">
          Only the newest notifications are shown. Use the underlying workspaces for complete workflow truth.
        </p>
      ) : null}
      <p className="text-sm text-slate-600">
        {inbox.evaluatedNotificationCount} visible notification{inbox.evaluatedNotificationCount === 1 ? "" : "s"}.
        Reading or dismissing one does not complete its underlying work.
      </p>
      <ul className="space-y-3">
        {items.map((notification) => {
          const pending = pendingKey === notification.notificationKey;
          return (
            <li
              key={notification.notificationKey}
              className={`rounded-2xl border bg-white p-5 shadow-sm ${
                notification.state === "unread" ? "border-red-200" : "border-slate-200"
              }`}
            >
              <div className="flex flex-col gap-4 sm:flex-row sm:items-start sm:justify-between">
                <div>
                  <div className="flex flex-wrap items-center gap-2">
                    <h2 className="text-lg font-bold text-slate-950">{notification.title}</h2>
                    <span className={`rounded-full px-2.5 py-1 text-xs font-bold ${
                      notification.state === "unread"
                        ? "bg-red-100 text-red-900" : "bg-slate-100 text-slate-700"
                    }`}>
                      {notification.state === "unread" ? "Unread" : "Read"}
                    </span>
                  </div>
                  <p className="mt-2 text-sm text-slate-700">{notification.detail}</p>
                  <time className="mt-2 block text-xs text-slate-500" dateTime={notification.issuedAt}>
                    Issued {issuedLabel(notification.issuedAt)}
                  </time>
                </div>
                <div className="flex shrink-0 flex-wrap gap-2">
                  <button type="button" disabled={pending}
                    onClick={() => void open(notification)}
                    className="rounded-lg bg-red-700 px-3 py-2 text-sm font-bold text-white disabled:opacity-60">
                    Open source
                  </button>
                  {notification.state === "unread" ? (
                    <button type="button" disabled={pending}
                      onClick={() => void transition(notification, "read")}
                      className="rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm font-bold disabled:opacity-60">
                      Mark read
                    </button>
                  ) : null}
                  <button type="button" disabled={pending}
                    onClick={() => void transition(notification, "dismiss")}
                    className="rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm font-bold disabled:opacity-60">
                    Dismiss
                  </button>
                </div>
              </div>
              <p aria-live="polite" className="mt-3 text-sm font-semibold text-red-800">
                {messages[notification.notificationKey] ?? ""}
              </p>
            </li>
          );
        })}
      </ul>
    </div>
  );
}
