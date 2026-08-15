interface PageContainerProps {
  children: React.ReactNode;
}

export function PageContainer({ children }: PageContainerProps) {
  return <div className="min-w-0 space-y-6 p-4 sm:p-6 lg:p-8">{children}</div>;
}
