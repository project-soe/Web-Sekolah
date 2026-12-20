import type { Metadata } from "next";
import { requirePlatformRole } from "@/lib/auth/platform-session";

export const metadata: Metadata = {
  title: { default: "Platform Console", template: "%s | Platform" },
  robots: { index: false, follow: false },
};

export default async function PlatformLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  const session = await requirePlatformRole("super_admin");

  return (
    <div className="min-h-dvh bg-muted/40">
      <header className="border-b border-border bg-background">
        <div className="mx-auto flex max-w-7xl items-center justify-between gap-4 px-4 py-4 sm:px-6 lg:px-8">
          <div>
            <p className="text-xs font-semibold uppercase tracking-[0.16em] text-primary">
              Web Sekolah
            </p>
            <p className="mt-1 text-lg font-bold">Platform Console</p>
          </div>
          <div className="text-right">
            <p className="text-sm font-medium">Super Admin</p>
            <p className="text-xs text-muted-foreground">{session.email || "Akun platform"}</p>
          </div>
        </div>
      </header>
      <main className="mx-auto w-full max-w-7xl px-4 py-8 sm:px-6 lg:px-8">
        {children}
      </main>
    </div>
  );
}
