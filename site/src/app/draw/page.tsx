import Link from "next/link";
import { FundingBar } from "@/components/FundingBar";
import { DEMO_MODE, usd } from "@/lib/config";
import { getDraw, getLimits, getMe } from "@/lib/data";
import { redrawAction } from "./actions";

export const dynamic = "force-dynamic";

function timeLeft(iso: string) {
  const h = Math.max(0, Math.round((new Date(iso).getTime() - Date.now()) / 3600_000));
  return h <= 1 ? "under an hour" : `${h} hours`;
}

export default async function DrawPage({ searchParams }: { searchParams: Promise<{ err?: string; new?: string }> }) {
  const { err, new: fresh } = await searchParams;
  const me = await getMe();

  if (!me && !DEMO_MODE) {
    return (
      <div style={{ maxWidth: 560, margin: "48px auto" }} className="panel stack">
        <h1 className="section" style={{ margin: 0 }}>Draw a name</h1>
        <p style={{ margin: 0 }}>
          No browsing here. Like Secret Santa, you pull one name out of the hat and that&apos;s who you give to.
          Cover the whole gift or chip in any amount.
        </p>
        <Link href="/login?next=/draw" className="btn">Sign in to draw</Link>
      </div>
    );
  }

  const [{ wish, expiresAt, redrawsLeft }, limits] = await Promise.all([getDraw(), getLimits()]);

  if (!wish) {
    return (
      <div style={{ maxWidth: 560, margin: "48px auto" }} className="panel stack">
        <h1 className="section" style={{ margin: 0 }}>The hat is empty</h1>
        <p style={{ margin: 0 }}>Every wish is covered right now. Check back soon, or make one of your own.</p>
        <Link href="/wish/new" className="btn">Make a wish</Link>
      </div>
    );
  }

  const left = Math.max(0, wish.price_usd_cents - wish.collected_usd_cents - wish.pledged_usd_cents);

  return (
    <div style={{ maxWidth: 640, margin: "40px auto" }} className="stack">
      <div style={{ textAlign: "center" }}>
        <span className="eyebrow">{fresh ? "New name drawn" : "You drew"}</span>
        <h1 className="section" style={{ margin: "4px 0 0" }}>
          {wish.is_anonymous ? "Someone out there" : wish.display_name}
        </h1>
      </div>
      {err && <div className="notice err">{err}</div>}

      <div className="panel stack">
        <div className="row" style={{ justifyContent: "space-between" }}>
          <span className={`pill ${wish.tier}`}>{wish.tier}</span>
          {wish.owner_score > 0 && <span className="hint">⭐ Giver: {wish.owner_score} pts</span>}
        </div>
        <div style={{ fontSize: "2rem", fontWeight: 800 }}>{usd(wish.price_usd_cents)}</div>
        <h2 style={{ margin: 0, fontSize: "1.4rem" }}>{wish.title}</h2>
        {wish.description && <p style={{ margin: 0 }}>{wish.description}</p>}
        {!wish.is_anonymous && wish.bio && <div className="hint">{wish.bio}</div>}
        <FundingBar wish={wish} detailed />
        <Link href={`/wish/${wish.id}`} className="btn">
          {left < wish.price_usd_cents ? `Chip in (${usd(left)} to go)` : "Grant this wish"}
        </Link>
        <p className="hint" style={{ margin: 0 }}>Cover all of it or any part, from {usd(Math.min(limits.min_contribution_cents, left))} up. Each gift unlocks one wish of your own.</p>
      </div>

      {!DEMO_MODE && expiresAt && (
        <div className="row" style={{ justifyContent: "center" }}>
          {redrawsLeft > 0 ? (
            <form action={redrawAction}>
              <button className="btn secondary small">Put it back and draw again ({redrawsLeft} left)</button>
            </form>
          ) : (
            <span className="hint">This name is yours for {timeLeft(expiresAt)}. Give, and you can draw again right away.</span>
          )}
        </div>
      )}
    </div>
  );
}
