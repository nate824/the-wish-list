import Link from "next/link";
import { redirect } from "next/navigation";
import { DEMO_MODE, usd } from "@/lib/config";
import { getLimits, getMe } from "@/lib/data";
import { STRIPE_ENABLED } from "@/lib/payments/stripe";
import { WishForm } from "./WishForm";

export const dynamic = "force-dynamic";

export default async function NewWish() {
  const [me, limits] = await Promise.all([getMe(), getLimits()]);
  if (!DEMO_MODE && !me) redirect("/login?next=/wish/new");

  return (
    <div style={{ maxWidth: 560, margin: "40px auto" }} className="stack">
      <h2 className="section" style={{ margin: 0 }}>Make a wish</h2>
      {me && !me.canPost ? (
        <div className="panel stack">
          <b>Give first, then wish.</b>
          <p style={{ margin: 0 }}>
            Like Secret Santa: draw a name and give to it, even {usd(limits.min_contribution_cents)}. Each gift you make
            unlocks one wish of your own. Card chip-ins count the moment you pledge.
          </p>
          <Link href="/draw" className="btn">Draw a name</Link>
        </div>
      ) : (<>
      <div className="notice">
        Your wish goes into the hat right away. It gets drawn more often the more you give to others:{" "}
        {me && me.givingScore > 0
          ? <>you have <b>{me.givingScore} giving points</b> from helping {me.wishesHelped} wish{me.wishesHelped === 1 ? "" : "es"}.</>
          : <>you have no giving points yet, so it gets the standard odds. <Link href="/draw">Draw a name and chip in</Link>, even {usd(limits.min_contribution_cents)}, to boost them.</>}
      </div>
      <WishForm stripeEnabled={STRIPE_ENABLED} maxPriceCents={limits.max_price_cents} userId={me?.id ?? null} />
      </>)}
    </div>
  );
}
