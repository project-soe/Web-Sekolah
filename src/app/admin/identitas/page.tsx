import type { Metadata } from "next";
import { ErrorState } from "@/components/ui/states";
import { ImageUploader } from "@/features/school/image-uploader";
import { IdentityForm } from "@/features/school/identity-form";
import { SchoolLegalForm } from "@/features/school/legal-form";
import { getSchoolSettings } from "@/features/school/queries";
import { requirePermission } from "@/lib/auth/session";
import { publicMediaUrl } from "@/lib/storage/media-url";

export const metadata: Metadata = { title: "Identitas Sekolah" };
export const dynamic = "force-dynamic";

type LegalSettings = {
  establishment_decree_number: string | null;
  establishment_decree_date: string | null;
  establishment_issuer: string | null;
  operational_decree_number: string | null;
  operational_decree_date: string | null;
  operational_valid_until: string | null;
  operational_issuer: string | null;
  accreditation_status: string | null;
  accreditation_score: number | null;
  accreditation_decree_number: string | null;
  accreditation_date: string | null;
  accreditation_valid_until: string | null;
  accreditation_issuer: string | null;
};

export default async function IdentityPage({ searchParams }: { searchParams: Promise<{ saved?: string; error?: string }> }) {
  await requirePermission("school:update");
  const [settings, params] = await Promise.all([getSchoolSettings(), searchParams]);
  return (
    <div className="flex flex-col gap-6">
      <h1 className="text-2xl font-bold">Identitas Sekolah</h1>
      {params.saved === "legalitas" && <p role="status" className="rounded-lg border border-success/30 bg-success/10 p-3 text-sm">Legalitas dan akreditasi berhasil disimpan.</p>}
      {params.error && <p role="alert" className="rounded-lg border border-danger/30 bg-danger/10 p-3 text-sm text-danger">{params.error === "akses" ? "Akses tidak diizinkan." : params.error === "legalitas" ? "Data legalitas atau akreditasi tidak valid. Periksa kembali isian." : "Perubahan gagal disimpan. Silakan coba lagi."}</p>}
      {settings ? (
        <>
          <div className="grid max-w-3xl gap-6 sm:grid-cols-2">
            <ImageUploader kind="logo" title="Logo sekolah" hint="PNG atau WebP, latar transparan lebih baik." currentUrl={publicMediaUrl(settings.logo_path)} maxDim={512} previewClass="aspect-square w-full max-w-48" />
            <ImageUploader kind="hero" title="Foto utama" hint="Foto gedung atau kegiatan, orientasi landscape." currentUrl={publicMediaUrl(settings.hero_image_path)} maxDim={1920} previewClass="aspect-video w-full" />
          </div>
          <IdentityForm initial={settings} />
          <SchoolLegalForm initial={settings as unknown as LegalSettings} />
        </>
      ) : (
        <ErrorState title="Gagal memuat identitas" description="Muat ulang halaman atau coba beberapa saat lagi." />
      )}
    </div>
  );
}
