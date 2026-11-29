"use client";

import { useFormStatus } from "react-dom";
import { ArrowRight, Loader2 } from "lucide-react";
import { buttonVariants } from "@/components/ui/button";

export function AdmissionSubmitButton() {
  const { pending } = useFormStatus();

  return (
    <button
      type="submit"
      disabled={pending}
      aria-busy={pending}
      className={buttonVariants({
        size: "lg",
        className: pending
          ? "animate-pulse ring-4 ring-primary/30 shadow-lg shadow-primary/40 disabled:opacity-100"
          : "shadow-md shadow-primary/15",
      })}
    >
      {pending ? (
        <>
          <Loader2 className="size-4 animate-spin" aria-hidden />
          Mengirim pendaftaran…
        </>
      ) : (
        <>
          Kirim pendaftaran
          <ArrowRight className="size-4" aria-hidden />
        </>
      )}
    </button>
  );
}
