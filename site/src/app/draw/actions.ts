"use server";

import { redirect } from "next/navigation";
import { getDraw } from "@/lib/data";

/** Put the name back in the hat and deal another (once per draw). */
export async function redrawAction() {
  const d = await getDraw(true);
  redirect(d.error ? `/draw?err=${encodeURIComponent(d.error)}` : "/draw?new=1");
}
