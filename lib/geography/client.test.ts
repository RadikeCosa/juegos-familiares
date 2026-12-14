import { describe, expect, it, vi } from "vitest";
import { geographyRequest } from "./client";
const { rpc } = vi.hoisted(() => ({ rpc: vi.fn() }));
vi.mock("../supabase/browser-client", () => ({ createBrowserSupabaseClient: () => ({ rpc }) }));
function respond(error: { code: string; message: string }) {
  rpc.mockReturnValue({ abortSignal: () => Promise.resolve({ data: null, error }) });
}
describe("Geography request errors", () => {
  it.each(["42501", "28000"])("explains access failure %s without exposing SQL details", async code => {
    respond({ code, message: "permission denied for function geography_action" });
    await expect(geographyRequest("/api/geografia")).rejects.toMatchObject({
      code: "ACCESS_REQUIRED", message: "Entrá a tu grupo desde Juegos Familiares para jugar y guardar tu avance.",
    });
  });
  it("preserves version conflicts for recovery", async () => {
    respond({ code: "G0002", message: "La partida cambió." });
    await expect(geographyRequest("/api/geografia")).rejects.toMatchObject({ code: "VERSION_CONFLICT" });
  });
});
