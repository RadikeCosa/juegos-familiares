import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it, vi } from "vitest";
import { GeographyAccessContent } from "./Access";
import type { PlatformBootstrapState } from "../../lib/supabase/platform-bootstrap";

const recognized: PlatformBootstrapState = {
  status: "recognized",
  player: { id: "p", groupId: "g", nickname: "Jugador", createdAt: "2026-12-14" },
  group: { id: "g", name: "Grupo", adminPlayerId: "p", createdAt: "2026-12-14" },
};
function render(state: PlatformBootstrapState) {
  const game = vi.fn(() => createElement("p", null, "Juego privado"));
  const markup = renderToStaticMarkup(createElement(GeographyAccessContent, {
    state, onRetry: vi.fn(),
  }, createElement(game)));
  return { markup, game };
}

describe("Geography access", () => {
  it("does not mount gameplay before a recognized group context", () => {
    const states: PlatformBootstrapState[] = [
      { status: "loading" }, { status: "unrecognized", reason: "no-auth" },
      { status: "unrecognized", reason: "no-player" }, { status: "connection-error" },
      { status: "inconsistent", reason: "player-without-group" },
    ];
    for (const state of states) {
      const { markup, game } = render(state);
      expect(game).not.toHaveBeenCalled();
      expect(markup).not.toContain("Juego privado");
    }
  });
  it("renders gameplay for the recognized player", () => {
    const { markup, game } = render(recognized);
    expect(game).toHaveBeenCalledOnce();
    expect(markup).toContain("Juego privado");
  });
  it("offers group entry and public study for visitors without access", () => {
    const { markup } = render({ status: "unrecognized", reason: "no-auth" });
    expect(markup).toContain("Entrá a tu grupo para jugar");
    expect(markup).toContain('href="/"');
    expect(markup).toContain('href="/geografia"');
    expect(markup).not.toContain("Reintentar");
  });
  it("offers retry for connection failures without claiming the group is missing", () => {
    const { markup } = render({ status: "connection-error" });
    expect(markup).toContain("Reintentar");
    expect(markup).not.toContain("Entrá a tu grupo para jugar");
  });
});
