import type { Metadata } from "next";

export const metadata: Metadata = {
  title: "Ringkasan Platform",
  robots: { index: false, follow: false },
};

const plannedModules = [
  {
    title: "Sekolah dan tenant",
    description:
      "Pendaftaran sekolah, status tenant, domain terverifikasi, dan siklus aktivasi.",
    status: "Belum tersedia",
  },
  {
    title: "Akun dan akses platform",
    description:
      "Pengelolaan super admin dan platform support dengan audit setiap perubahan.",
    status: "Belum tersedia",
  },
  {
    title: "Pemantauan layanan",
    description:
      "Status integrasi, kesehatan layanan, dan ringkasan operasional lintas sekolah.",
    status: "Belum tersedia",
  },
];

export default function PlatformOverviewPage() {
  return (
    <div className="flex flex-col gap-8">
      <header className="max-w-3xl">
        <p className="text-sm font-medium text-muted-foreground">
          Administrasi tingkat platform
        </p>
        <h1 className="mt-2 text-3xl font-bold tracking-tight">
          Ringkasan Platform
        </h1>
        <p className="mt-3 text-sm leading-6 text-muted-foreground">
          Area ini terpisah dari Dashboard Admin Sekolah. Hak akses platform
          tidak otomatis memberikan keanggotaan atau izin pada sekolah mana pun.
        </p>
      </header>

      <section
        aria-labelledby="platform-boundary-title"
        className="rounded-xl border border-border bg-background p-5"
      >
        <h2 id="platform-boundary-title" className="font-semibold">
          Batas akses aktif
        </h2>
        <ul className="mt-3 grid gap-2 text-sm text-muted-foreground sm:grid-cols-2">
          <li className="rounded-lg bg-muted/60 p-3">
            Konsol ini hanya menerima role platform <strong className="text-foreground">super_admin</strong>.
          </li>
          <li className="rounded-lg bg-muted/60 p-3">
            Role <strong className="text-foreground">platform_support</strong> tidak memperoleh akses super-admin.
          </li>
          <li className="rounded-lg bg-muted/60 p-3">
            Akses sekolah tetap diperiksa melalui membership dan permission sekolah.
          </li>
          <li className="rounded-lg bg-muted/60 p-3">
            Tidak ada tenant yang dibuat atau diaktifkan dari halaman ini.
          </li>
        </ul>
      </section>

      <section aria-labelledby="platform-modules-title">
        <div className="mb-4">
          <h2 id="platform-modules-title" className="text-lg font-semibold">
            Modul platform
          </h2>
          <p className="mt-1 text-sm text-muted-foreground">
            Kerangka awal. Modul operasional akan diaktifkan setelah alur bootstrap
            dan kontrol audit selesai.
          </p>
        </div>
        <div className="grid gap-4 md:grid-cols-3">
          {plannedModules.map((module) => (
            <article
              key={module.title}
              className="rounded-xl border border-border bg-background p-5"
            >
              <div className="flex items-start justify-between gap-3">
                <h3 className="font-semibold">{module.title}</h3>
                <span className="shrink-0 rounded-full border border-border px-2 py-1 text-xs text-muted-foreground">
                  {module.status}
                </span>
              </div>
              <p className="mt-3 text-sm leading-6 text-muted-foreground">
                {module.description}
              </p>
            </article>
          ))}
        </div>
      </section>
    </div>
  );
}
