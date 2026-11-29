"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import { useEffect, useState } from "react";

type Props = { signedIn: boolean; isAdmin: boolean };

/** Inline links on wide screens; a menu button with a drop-down panel on phones. */
export default function SiteNav({ signedIn, isAdmin }: Props) {
  const [open, setOpen] = useState(false);
  const pathname = usePathname();

  // Close the menu after navigating.
  useEffect(() => setOpen(false), [pathname]);

  return (
    <>
      <button
        type="button"
        className={`navtoggle${open ? " open" : ""}`}
        aria-expanded={open}
        aria-controls="site-menu"
        aria-label={open ? "Close menu" : "Open menu"}
        onClick={() => setOpen((o) => !o)}
      >
        <span /><span /><span />
      </button>
      <nav id="site-menu" className={`main${open ? " open" : ""}`}>
        <Link href="/feed">Browse<span className="wide"> wishes</span></Link>
        <Link href="/wish/new">Post<span className="wide"> a wish</span></Link>
        {signedIn && <Link href="/gifts">Gifts</Link>}
        {signedIn && <Link href="/payouts">Payouts</Link>}
        {isAdmin && <Link href="/admin">Review</Link>}
        {signedIn ? (
          <form action="/auth/signout" method="post"><button className="btn small secondary">Sign out</button></form>
        ) : (
          <Link href="/login" className="btn small">Sign in</Link>
        )}
      </nav>
    </>
  );
}
