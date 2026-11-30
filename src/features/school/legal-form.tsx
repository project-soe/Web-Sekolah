import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { saveSchoolLegalInfo } from "./legal-actions";

type LegalValues = {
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

const inputClass = "min-h-10 w-full rounded-lg border border-border bg-background px-3 text-sm";
function TextInput({ name, label, value, type = "text" }: { name: keyof LegalValues; label: string; value: string | number | null; type?: string }) {
  return <label className="grid gap-1 text-sm"><span className="font-medium">{label}</span><input className={inputClass} name={name} type={type} defaultValue={value ?? ""} maxLength={200}/></label>;
}

export function SchoolLegalForm({ initial }: { initial: LegalValues }) {
  return <form action={saveSchoolLegalInfo} className="flex max-w-3xl flex-col gap-6">
    <Card>
      <CardHeader><CardTitle>Legalitas sekolah</CardTitle><p className="text-sm text-muted-foreground">Isi sesuai dokumen resmi yang diterbitkan instansi berwenang.</p></CardHeader>
      <CardContent className="grid gap-4 sm:grid-cols-2">
        <TextInput name="establishment_decree_number" label="Nomor SK pendirian" value={initial.establishment_decree_number}/>
        <TextInput name="establishment_decree_date" label="Tanggal SK pendirian" type="date" value={initial.establishment_decree_date}/>
        <div className="sm:col-span-2"><TextInput name="establishment_issuer" label="Pejabat/instansi penerbit SK pendirian" value={initial.establishment_issuer}/></div>
        <TextInput name="operational_decree_number" label="Nomor SK operasional/izin operasional" value={initial.operational_decree_number}/>
        <TextInput name="operational_decree_date" label="Tanggal SK operasional" type="date" value={initial.operational_decree_date}/>
        <TextInput name="operational_valid_until" label="Berlaku sampai (jika ada)" type="date" value={initial.operational_valid_until}/>
        <div className="sm:col-span-2"><TextInput name="operational_issuer" label="Pejabat/instansi penerbit SK operasional" value={initial.operational_issuer}/></div>
      </CardContent>
    </Card>
    <Card>
      <CardHeader><CardTitle>Data akreditasi</CardTitle><p className="text-sm text-muted-foreground">Lengkapi sesuai sertifikat atau keputusan akreditasi terbaru.</p></CardHeader>
      <CardContent className="grid gap-4 sm:grid-cols-2">
        <label className="grid gap-1 text-sm"><span className="font-medium">Peringkat/status akreditasi</span><select className={inputClass} name="accreditation_status" defaultValue={initial.accreditation_status ?? ""}><option value="">Pilih status</option><option value="A">A / Unggul</option><option value="B">B / Baik</option><option value="C">C / Cukup</option><option value="Tidak Terakreditasi">Tidak terakreditasi</option><option value="Belum Terakreditasi">Belum terakreditasi</option></select></label>
        <TextInput name="accreditation_score" label="Nilai akreditasi (0–100, jika ada)" type="number" value={initial.accreditation_score}/>
        <TextInput name="accreditation_decree_number" label="Nomor SK/sertifikat akreditasi" value={initial.accreditation_decree_number}/>
        <TextInput name="accreditation_date" label="Tanggal penetapan" type="date" value={initial.accreditation_date}/>
        <TextInput name="accreditation_valid_until" label="Berlaku sampai" type="date" value={initial.accreditation_valid_until}/>
        <TextInput name="accreditation_issuer" label="Lembaga penerbit/penetap" value={initial.accreditation_issuer}/>
      </CardContent>
    </Card>
    <div className="flex justify-end"><button className="min-h-10 rounded-lg bg-primary px-5 text-sm font-semibold text-primary-foreground" type="submit">Simpan legalitas dan akreditasi</button></div>
  </form>;
}
