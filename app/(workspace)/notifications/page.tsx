import { notFound } from "next/navigation";

import { ApplicationHeader } from "@/components/application-shell/application-header";
import { PageContainer } from "@/components/application-shell/page-container";
import { ClientActionNotificationInboxView } from "@/components/notifications/client-action-notification-inbox";
import { loadClientActionNotifications } from "@/lib/client-action-notifications";

export const metadata = { title: "Notifications" };

export default async function NotificationsPage() {
  let inbox;
  try {
    inbox = await loadClientActionNotifications();
  } catch {
    notFound();
  }
  return (
    <>
      <ApplicationHeader eyebrow="In-app awareness" title="Notifications" />
      <PageContainer>
        <div className="mb-6 max-w-3xl">
          <p className="text-sm leading-6 text-slate-700">
            Action notices from exact Atlas Request and Report events. Atlas has not sent email or SMS,
            and the underlying workspace remains authoritative.
          </p>
        </div>
        <ClientActionNotificationInboxView inbox={inbox} />
      </PageContainer>
    </>
  );
}
