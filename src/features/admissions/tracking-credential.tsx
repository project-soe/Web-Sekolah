"use client";

import { useEffect, useState } from "react";

export function TrackingCredential() {
  const [token, setToken] = useState("");
  const [copied, setCopied] = useState(false);

  useEffect(() => {
    const value =
      new URLSearchParams(window.location.hash.slice(1)).get("token") ?? "";

    if (!/^[0-9a-f]{64}$/.test(value)) return;

    window.history.replaceState(
      null,
      "",
      window.location.pathname + window.location.search,
    );

    // Defer the state update until after the effect has completed.
    queueMicrotask(() => setToken(value));
  }, []);

  if (!token) {
    return (
      <p className="mt-3 text-sm text-muted-foreground">
        Kode rahasia hanya ditampilkan satu kali setelah pengajuan berhasil.
        Jika halaman ini dimuat ulang sebelum kode disimpan, kode tidak dapat
        dipulihkan.
      </p>
    );
  }

  return (
    <div className="mt-4 rounded-xl bg-muted p-4 text-left">
      <p className="text-xs font-semibold uppercase tracking-wide text-muted-foreground">
        Kode rahasia pelacakan
      </p>
      <code className="mt-2 block break-all text-sm font-semibold">{token}</code>
      <button
        type="button"
        onClick={() => {
          if (!navigator.clipboard) {
            setCopied(false);
            return;
          }
          void navigator.clipboard
            .writeText(token)
            .then(() => setCopied(true))
            .catch(() => setCopied(false));
        }}
        className="mt-3 rounded-md border border-border bg-background px-3 py-2 text-sm font-medium"
      >
        {copied ? "Kode tersalin" : "Salin kode pelacakan"}
      </button>
      <p className="mt-2 text-xs text-muted-foreground">
        Simpan terpisah dari nomor pendaftaran. Sekolah tidak dapat melihat atau
        memulihkan kode ini.
      </p>
    </div>
  );
}
