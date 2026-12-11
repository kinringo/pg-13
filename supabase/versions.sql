-- Workbench version history for a saved prompt: every version the user kept,
-- oldest first, as [{"v": 1, "text": "...", "request": null}, ...].
--
-- Additive: nullable, so existing rows and older app builds that never send
-- `versions` keep working; the app treats null as "only the final version".
-- Safe to re-run.

alter table public.prompt_history
  add column if not exists versions jsonb;
