"use client";

import Link from "next/link";
import { useEffect, useState, type ReactNode } from "react";
import { createBrowserSupabaseClient } from "../../lib/supabase/browser-client";
import {
  bootstrapPlatformContext,
  type PlatformBootstrapClient,
  type PlatformBootstrapState,
} from "../../lib/supabase/platform-bootstrap";
import styles from "./game.module.css";

export function GeographyAccessContent({ state, children, onRetry }: {
  state: PlatformBootstrapState;
  children?: ReactNode;
  onRetry: () => void;
}) {
  if (state.status === "recognized") return children;
  if (state.status === "loading") return <p role="status">Comprobando tu acceso a Geografía…</p>;
  if (state.status === "connection-error") return <section className={styles.games}>
    <h1>No pudimos comprobar tu acceso</h1>
    <p>Revisá tu conexión y volvé a intentar.</p>
    <button className={styles.secondary} onClick={onRetry}>Reintentar</button>
  </section>;
  return <section className={styles.games}>
    <p className={styles.kicker}>Geografía · Sudamérica</p>
    <h1>{state.status === "inconsistent" ? "Recuperá tu acceso" : "Entrá a tu grupo para jugar"}</h1>
    <p>Entrá a tu grupo desde Juegos Familiares para jugar y guardar tu avance.</p>
    <div className={styles.actions}>
      <Link className={styles.secondary} href="/">Ir a Juegos Familiares</Link>
      <Link className={styles.familyLink} href="/geografia">Explorar los países sin jugar</Link>
    </div>
  </section>;
}

export function GeographyAccess({ children }: { children: ReactNode }) {
  const [state, setState] = useState<PlatformBootstrapState>({ status: "loading" });
  const [retry, setRetry] = useState(0);
  useEffect(() => {
    let live = true;
    void bootstrapPlatformContext(createBrowserSupabaseClient() as unknown as PlatformBootstrapClient)
      .then(context => { if (live) setState(context); });
    return () => { live = false; };
  }, [retry]);
  return <GeographyAccessContent state={state} onRetry={() => {
    setState({ status: "loading" });
    setRetry(value => value + 1);
  }}>{children}</GeographyAccessContent>;
}
