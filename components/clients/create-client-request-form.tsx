"use client";

import { useRef, useState, useSyncExternalStore } from "react";
import { useRouter } from "next/navigation";

import { createClientRequestAction } from "@/app/client-request-actions";

type Option = { id: string; label: string };

const fieldClass = "rounded-lg border border-slate-300 bg-white px-3 py-2.5 text-sm disabled:bg-slate-100";

export function CreateClientRequestForm({ clientId, owners, contacts }: {
  clientId: string;
  owners: Option[];
  contacts: Option[];
}) {
  const router = useRouter();
  const hydrated = useSyncExternalStore(() => () => {}, () => true, () => false);
  const locked = useRef(false);
  const operation = useRef<string | null>(null);
  const [pending, setPending] = useState(false);
  const [message, setMessage] = useState("");

  async function submit(formData: FormData) {
    if (locked.current) return;
    const owner = owners[Number(formData.get("owner"))];
    const contactIndex = String(formData.get("contact") ?? "");
    const contact = contactIndex === "" ? null : contacts[Number(contactIndex)];
    if (!owner || (contactIndex !== "" && !contact)) {
      setMessage("Choose a responsible owner and try again.");
      return;
    }
    locked.current = true;
    setPending(true);
    setMessage("");
    operation.current ??= crypto.randomUUID();
    try {
      const result = await createClientRequestAction({
        clientId,
        kind: formData.get("kind"),
        title: formData.get("title"),
        instructions: formData.get("instructions"),
        responsibleOwnerMembershipId: owner.id,
        clientContactId: contact?.id ?? null,
        channel: formData.get("channel"),
        dueOn: formData.get("dueOn") || null,
        sensitivity: formData.get("sensitivity"),
        linkedTaskId: null,
        sourceSystem: null,
        sourceReference: null,
        operationId: operation.current,
      });
      if (result.ok) {
        operation.current = null;
        setMessage(result.request.replayed
          ? "The earlier Client Request was safely replayed."
          : "Client Request created. It is now Waiting on Client.");
        router.refresh();
        return;
      }
      setMessage(result.code === "CLIENT_REQUEST_STALE_VERSION"
        ? "Client Request context changed. Refresh and try again."
        : "The Client Request could not be created. Review the details and try again.");
    } catch {
      setMessage("The Client Request could not be created. Try again.");
    } finally {
      locked.current = false;
      setPending(false);
    }
  }

  if (owners.length === 0) {
    return <p className="rounded-xl border border-amber-200 bg-amber-50 p-4 text-sm text-amber-950">An eligible internal owner is required before creating a Client Request.</p>;
  }

  return (
    <form action={submit} className="rounded-2xl border border-cyan-200 bg-cyan-50/60 p-5">
      <div className="grid gap-4 lg:grid-cols-2">
        <label className="grid gap-1 text-sm font-bold">Request kind
          <select name="kind" className={fieldClass} disabled={!hydrated || pending} defaultValue="information">
            <option value="information">Information</option><option value="asset">Asset</option>
            <option value="document">Document</option><option value="approval">Approval</option>
            <option value="confirmation">Confirmation</option>
          </select>
        </label>
        <label className="grid gap-1 text-sm font-bold">External channel
          <select name="channel" className={fieldClass} disabled={!hydrated || pending} defaultValue="email">
            <option value="email">Email</option><option value="phone">Phone</option>
            <option value="meeting">Meeting</option><option value="other">Other</option>
          </select>
        </label>
        <label className="grid gap-1 text-sm font-bold lg:col-span-2">Safe title
          <input name="title" required className={fieldClass} disabled={!hydrated || pending} />
        </label>
        <label className="grid gap-1 text-sm font-bold lg:col-span-2">Instructions
          <textarea name="instructions" required rows={4} className={fieldClass} disabled={!hydrated || pending} />
        </label>
        <label className="grid gap-1 text-sm font-bold">Responsible internal owner
          <select name="owner" className={fieldClass} disabled={!hydrated || pending} defaultValue="0">
            {owners.map((owner, index) => <option key={owner.id} value={index}>{owner.label}</option>)}
          </select>
        </label>
        <label className="grid gap-1 text-sm font-bold">Client contact (optional)
          <select name="contact" className={fieldClass} disabled={!hydrated || pending} defaultValue="">
            <option value="">No specific contact</option>
            {contacts.map((contact, index) => <option key={contact.id} value={index}>{contact.label}</option>)}
          </select>
        </label>
        <label className="grid gap-1 text-sm font-bold">Due date (optional)
          <input name="dueOn" type="date" className={fieldClass} disabled={!hydrated || pending} />
        </label>
        <label className="grid gap-1 text-sm font-bold">Sensitivity
          <select name="sensitivity" className={fieldClass} disabled={!hydrated || pending} defaultValue="standard">
            <option value="standard">Standard</option><option value="restricted">Restricted</option>
          </select>
        </label>
      </div>
      <p className="mt-4 rounded-lg border border-amber-200 bg-amber-50 p-3 text-sm text-amber-950">
        Atlas records how this Request was communicated; it does not send the message. Never enter passwords, API keys, payment-card data, or other credentials here. Record only that access was exchanged through a separate secure channel.
      </p>
      {message ? <p role="status" className="mt-3 text-sm font-semibold text-slate-800">{message}</p> : null}
      <button type="submit" disabled={!hydrated || pending} className="mt-4 rounded-lg bg-slate-950 px-4 py-2.5 text-sm font-bold text-white disabled:opacity-50">
        {pending ? "Creating Request..." : "Create Client Request"}
      </button>
    </form>
  );
}
