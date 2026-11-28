import type { Metadata } from "next";
import Link from "next/link";
import { requireAdmin } from "@/lib/auth/session";
import { can } from "@/lib/rbac/access";
import { createClient } from "@/lib/supabase/server";

export const metadata: Metadata = { title: "Dashboard" };
export const dynamic = "force-dynamic";

type Metric = {
  label: string;
  href: string;
  count: number | null;
  error: boolean;
  description: string;
};

async function loadCount(
  request: PromiseLike<{ count: number | null; error: { message: string } | null }>,
): Promise<{ count: number | null; error: boolean }> {
  try {
    const result = await request;
    return { count: result.error ? null : result.count ?? 0, error: Boolean(result.error) };
  } catch {
    return { count: null, error: true };
  }
}

function MetricCard({ metric }: { metric: Metric }) {
  return (
    <Link href={metric.href} className="group rounded-xl border border-border bg-card p-5 transition-colors hover:border-primary/50 hover:bg-muted/40">
      <p className="text-sm font-medium text-muted-foreground">{metric.label}</p>
      <p className="mt-3 text-3xl font-bold tabular-nums">
        {metric.error ? <span className="text-base text-danger">Gagal dimuat</span> : metric.count?.toLocaleString("id-ID")}
      </p>
      <p className="mt-2 text-xs text-muted-foreground">{metric.error ? "Periksa koneksi database dan izin akses." : metric.description}</p>
      <span className="mt-4 inline-flex text-sm font-semibold text-primary group-hover:underline">Buka data <span aria-hidden> →</span></span>
    </Link>
  );
}

export default async function AdminDashboardPage({
  searchParams,
}: {
  searchParams: Promise<{ akses?: string }>;
}) {
  const [{ akses }, session] = await Promise.all([searchParams, requireAdmin()]);
  const supabase = await createClient();
  const metrics: Metric[] = [];
  const checks: Promise<void>[] = [];

  const addMetric = (
    permission: string,
    label: string,
    href: string,
    description: string,
    query: () => PromiseLike<{ count: number | null; error: { message: string } | null }>,
  ) => {
    if (!can(session.access, permission)) return;
    const metric: Metric = { label, href, description, count: null, error: false };
    metrics.push(metric);
    checks.push(loadCount(query()).then((result) => {
      metric.count = result.count;
      metric.error = result.error;
    }));
  };

  addMetric("students:view", "Siswa aktif", "/admin/siswa", "Data induk siswa yang belum diarsipkan.", () =>
    supabase.from("students").select("id", { count: "exact", head: true }).eq("status", "active").is("archived_at", null));
  addMetric("teachers:view", "Guru dan tendik", "/admin/guru", "Data tenaga pendidik dan kependidikan.", () =>
    supabase.from("teachers").select("id", { count: "exact", head: true }));
  addMetric("departments:view", "Program keahlian", "/admin/jurusan", "Program keahlian yang dikelola sekolah.", () =>
    supabase.from("departments").select("id", { count: "exact", head: true }));
  addMetric("classes:view", "Rombongan belajar", "/admin/kelas", "Seluruh rombongan belajar yang tercatat.", () =>
    supabase.from("class_groups").select("id", { count: "exact", head: true }));
  addMetric("students:view", "Pengajuan Portal menunggu", "/admin/akses-siswa", "Pengajuan penautan akun Portal Siswa yang menunggu verifikasi.", () =>
    supabase.from("student_portal_registration_requests").select("id", { count: "exact", head: true }).eq("status", "pending"));

  await Promise.all(checks);
  const hasErrors = metrics.some((metric) => metric.error);

  return (
    <div className="flex flex-col gap-6">
      <header>
        <p className="text-sm font-medium text-muted-foreground">Administrasi sekolah</p>
        <h1 className="mt-1 text-2xl font-bold">Dashboard</h1>
        <p className="mt-2 text-sm text-muted-foreground">Ringkasan data sekolah berdasarkan hak akses akun yang sedang masuk.</p>
      </header>
      {akses === "ditolak" && (
        <p role="alert" className="rounded-lg border border-danger/30 bg-danger/10 p-3 text-sm text-danger">
          Anda tidak memiliki akses ke halaman tersebut.
        </p>
      )}
      {hasErrors && (
        <p role="alert" className="rounded-lg border border-warning/30 bg-warning/10 p-3 text-sm">
          Sebagian statistik gagal dimuat. Angka yang tidak tersedia tidak ditampilkan sebagai nol; periksa izin akun dan koneksi database.
        </p>
      )}
      {metrics.length === 0 ? (
        <div className="rounded-xl border border-dashed border-border p-6">
          <h2 className="font-semibold">Belum ada statistik untuk hak akses ini</h2>
          <p className="mt-2 text-sm text-muted-foreground">Akun ini belum memiliki izin untuk melihat ringkasan data akademik.</p>
        </div>
      ) : (
        <section aria-label="Statistik sekolah" className="grid gap-4 sm:grid-cols-2 xl:grid-cols-3">
          {metrics.map((metric) => <MetricCard key={metric.href} metric={metric} />)}
        </section>
      )}
      <section className="rounded-xl border border-border bg-card p-5">
        <h2 className="font-semibold">Akses cepat</h2>
        <div className="mt-3 flex flex-wrap gap-2">
          {can(session.access, "attendance:view_all") && <Link className="rounded-lg border border-border px-3 py-2 text-sm hover:bg-muted" href="/admin/absensi">Rekap absensi</Link>}
          {can(session.access, "students:view") && <Link className="rounded-lg border border-border px-3 py-2 text-sm hover:bg-muted" href="/admin/siswa">Data siswa</Link>}
          {can(session.access, "classes:view") && <Link className="rounded-lg border border-border px-3 py-2 text-sm hover:bg-muted" href="/admin/kelas">Data kelas</Link>}
          {can(session.access, "news:view") && <Link className="rounded-lg border border-border px-3 py-2 text-sm hover:bg-muted" href="/admin/berita">Kelola berita</Link>}
          {can(session.access, "announcements:view") && <Link className="rounded-lg border border-border px-3 py-2 text-sm hover:bg-muted" href="/admin/pengumuman">Kelola pengumuman</Link>}
        </div>
      </section>
    </div>
  );
}
