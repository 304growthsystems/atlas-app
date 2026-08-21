import { DirectMailBoundary } from "@/components/application-shell/direct-mail-boundary";

export default function AdvertisersLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  return <DirectMailBoundary>{children}</DirectMailBoundary>;
}
