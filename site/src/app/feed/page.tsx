import { redirect } from "next/navigation";

/** Browsing is gone: givers draw one name out of the hat instead. Old links land on the draw. */
export default function Feed() {
  redirect("/draw");
}
