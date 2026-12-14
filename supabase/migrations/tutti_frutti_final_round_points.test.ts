import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";

const sql = readFileSync(
  new URL("./20261214163000_tutti_frutti_final_round_points.sql", import.meta.url), "utf8"
);

describe("Tutti Frutti final-round points migration", () => {
  it("returns a subtotal only when every configured category has a stored score", () => {
    expect(sql).toContain("count(answers.category_position) = expected_answers.category_count");
    expect(sql).toContain("count(answers.awarded_points) = expected_answers.category_count");
    expect(sql).toContain("sum(answers.awarded_points)::integer");
    expect(sql).toContain("'lastRoundPoints', ranked.last_round_points");
  });

  it("keeps final-result access restricted to the frozen session roster", () => {
    expect(sql).toContain("public.room_session_participants as roster");
    expect(sql).toContain("roster.session_id = target_session_id and roster.player_id = v_actor_id");
    expect(sql).toContain("revoke all on function public.get_tutti_frutti_final_result(uuid) from public, anon");
    expect(sql).toContain("grant execute on function public.get_tutti_frutti_final_result(uuid) to authenticated");
  });
});
