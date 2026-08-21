import { DirectMailBoundary } from "@/components/application-shell/direct-mail-boundary";

export default function ReportsLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  return <DirectMailBoundary>{children}</DirectMailBoundary>;
}
