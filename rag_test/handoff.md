# RAG Activity Generation: Handoff Notes

Running log for picking up work across sessions. Update this at sign-off.

Last updated: 2026-12-03 (end of session 1)

## Where we left off (read this first)

- Session 1 was review and design discussion only. **No code, prompt, or store
  changes have been made yet** (only this file was created). `system_prompt.md`
  is still the original prompt, moved by the user.
- We have agreed design principles (see "Decisions made") and a working target:
  Matrix-style accessible page + CBT/MBRP-style skill steps + worked example +
  homework-style practice / if-then plan.
- The assistant posed 8 questions to John and Jacki (see "Open questions");
  answers to Q1-Q3 (homework vs one sitting, delivery medium, skill list) gate
  the system prompt rewrite.
- Benchmark/control condition is flagged for a dedicated discussion.

## Team

- John (lab PI) and Jacki (clinical psychology doctoral student; author of the
  original scripts). Both work with the assistant on this project.

## Project goal

Build a RAG system in R (tidyverse + ragnar + ellmer) that generates many short,
printable CBT-style (and related approaches) activities for patients with alcohol
use disorder. Activities should be:

- Personalized to the patient and their current concerns or risks.
- Grounded in treatment manuals and books for alcohol and other SUDs (traceable
  to specific source passages).

Development happens in `rag_test/` (inside the `study_rag` repo,
`/home/jjcurtin/github/study_rag`).

## Current state of the code (as of 2026-12-03, before any changes by us)

Original author of existing scripts: Jacki Zhang (Nov 2026).

| File | Purpose |
|------|---------|
| `rag_generation.qmd` | Builds `manual.duckdb` ragnar store from PDFs in `manuals/`. Chunks with `markdown_chunk(target_size = 1600, target_overlap = .2)`. Builds FTS index. |
| `activity_generation.R` | Connects to store, builds Azure OpenAI chat via `ellmer::chat_azure_openai()` (model `gpt-5.6-luna`, `reasoning_effort = "none"`), registers `ragnar_register_tool_retrieve()`, generates activities. Includes a `goal_bank` (emotion / motivation / craving) with random goal + random n blanks (2-4). |
| `system_prompt.md` | (Moved/renamed by user 2026-12-03 from `system_prompt/1_prompt.txt`; `activity_generation.R` still reads the old folder and needs updating.) System prompt: retrieval rules (call tool, up to 3 searches, cite only retrieved), content rules (1000-2500 chars, grade 8 reading level, no em dashes, non-stigmatizing language, 2-4 blanks), output format (printable handout, one citation line). |
| `manuals/` | 11 redacted PDFs (see below). |
| `output/` | Example generated activities (.txt and .qmd). |
| `OLD/` | Earlier versions of prompt and scripts. |

Related material elsewhere in repo: `resources/` (`rag_documents.qmd`,
`fairuse_statement.qmd`, `fyp_measures.qmd`, `matrix_activities/` with csv +
PDFs of Matrix activities).

### Manuals in the store

| File | Source | Extraction method |
|------|--------|-------------------|
| `matrix_redact.pdf` | Matrix Model | `ragnar::read_as_markdown()` |
| `match01_redact.pdf`, `match02`, `match03`, `match06` | Project MATCH manuals | `read_as_markdown()` |
| `bcmd_redact.pdf` | Brief counseling manual | `read_as_markdown()` |
| `35_redact.pdf` | SAMHSA TIP 35 (motivational) | pymupdf4llm via reticulate (2-column layout) |
| `65_redact.pdf` | SAMHSA TIP 65 | pymupdf4llm |
| `combinedvol1_redact.pdf` | COMBINE CBI manual | pymupdf4llm |
| `coping_and_social_skills.pdf` | Coping & social skills training | `read_as_markdown()` |
| `treating_cocaine_redact.pdf` | Treating cocaine (CBT) | `read_as_markdown()` |

Note from qmd: rotate sideways pages before extraction.

## Issues identified (2026-12-03 review)

1. **Keyword-only retrieval.** Store created with `embed = NULL`; only `fts`
   (BM25) index. No semantic search.
2. **Provenance gaps.** pymupdf4llm path returns plain strings, so those chunks
   likely lack `origin` metadata. Retrieval is tool-driven (model decides), and
   retrieved chunks are not logged with outputs. Grounding is not auditable.
3. **Shared chat state.** All generations go through one `chat` object, so
   conversation history accumulates and earlier activities influence later ones.
4. **No personalization input.** Prompts only carry a goal + n blanks; no
   structured patient profile or current-risk information.
5. **Housekeeping.** Hard-coded Windows creds path (`S:/other/credentials_jackie.csv`),
   relative paths instead of `here::here()`, retrieval tool registered twice,
   `manual.duckdb` and PDFs appear to be tracked in git.

None of these have been addressed yet.

## Current focus: prompt engineering for generic activities

Goal: get the system to write *generic* (not yet personalized) homework-style
skill activities that keep the strengths of the Matrix IOP client handouts and
CBT manuals (e.g., MATCH CBT) while fixing their weaknesses (see "Decisions
made"). Originally framed as "comparable to Matrix"; that benchmark is now under
review. Personalization comes later.

### What the Matrix handouts look like (from `manuals/matrix_redact.pdf`)

87 pages, ~50 handouts coded IC (individual/conjoint), SCH (scheduling), CAL
(calendar), ERS (early recovery skills, ~15), RP (relapse prevention, ~30,
plus electives). Common features:

- **One named, memorable concept per handout** with a real explanation of
  *why*: trigger-thought-craving-use, relapse drift / "mooring lines", "Be
  smart, not strong", relapse justification (with sub-types), "islands to look
  forward to", HALT, the Wall / Honeymoon, abstinence violation, guilt vs shame.
- **Substantive psychoeducation** (1-4 short paragraphs), often interleaved
  with questions rather than one intro block followed by blanks (e.g., RP 1
  Alcohol, RP 6 Staying Busy alternate paragraph -> question).
- **Concrete examples**: sample self-talk quotes ("I've worked hard. I need a
  break."), sample triggers (Friday night, payday), example goals ("working out
  20 min, 3x/week").
- **Varied response formats**: checklists, Yes/No items, 1-4 rating scales with
  a total score (Recovery IQ), self-scored risk checklists with interpretation
  bands (Holidays: mild/moderate/severe), 0-100% charts, multi-column planning
  tables (now / want / steps / when), numbered lists, open reflective questions.
- **Question progression**: recognize the concept -> apply to self (past) ->
  plan (future). Questions are specific and personal, not generic.
- **Normalizing statements** ("everyone who stops drinking has these problems
  at first... it does get easier") and short all-caps take-home slogans.
- Length typically 1-3 pages, longer than our current 1000-2500 char limit.

Things NOT to imitate: stimulant focus, heavy 12-step framing, dated or
shaming language ("deciding to stay addicted", "addicted brain", "choosing to
relapse"), rubber-band snapping. Matrix handouts are also designed for use
with a counselor/group, whereas ours may be used standalone.

### Gaps in current generated outputs (`output/`)

- Thin, generic psychoeducation; no named concept/model, few concrete examples.
- Formulaic: intro paragraph + N single-line numbered blanks, every time. Format
  is largely dictated by the user prompt ("include exactly N fill-in prompts")
  and system prompt limits (1000-2500 chars, 2-4 blanks, one action).
- Citations are vague, and at least one looks fabricated
  (`activity_20261203_124745.txt` cites "Relapse Prevention Therapy", which is
  not a document in the store).

### Target topics and selected exemplars

Three topics: **motivation, craving, emotion regulation**. Selected Matrix
exemplars are in `resources/matrix_activities/Selected Matrix Activities.pdf`
(29 pp) and indexed (with rank within topic) in `selected_matrix_activities.csv`:

| Topic | Activities (rank) |
|-------|-------------------|
| Motivation | IC 2A Recovery Checklist (1), IC 2B Relapse Analysis Chart (2), IC 3A Treatment Evaluation (3), ERS 6A Five Common Challenges (4), RP 7 Motivation for Recovery (5), IC 3B Continuing Treatment Plan (na) |
| Craving | ERS 2A External Trigger Questionnaire (1), ERS 2B External Trigger Chart (2), ERS 3A Internal Trigger Questionnaire (3), ERS 3B Internal Trigger Chart (4), ERS 1A Triggers (5) |
| Emotion | RP 5 Guilt and Shame (1), RP 20 Recognizing Stress (2), RP 22 Reducing Stress (3), RP 18 Emotional Triggers (4), RP 23 Managing Anger (5), ERS 8 12-Step Sayings (6) |

### Assessment of exemplars as CBT-for-SUD activities (2026-12-03)

Strengths: functional-analysis backbone (trigger-thought-craving-use; external
and internal trigger self-monitoring; 0-100% risk hierarchy; IC 2B is a chain
analysis); low-burden recognition formats (checklists, emotion word list);
concrete examples and quotes; destigmatizing psychoeducation (RP 5);
MI-congruent idea in RP 7 (reasons change; rewards of sober life sustain).

Weaknesses: mostly awareness/assessment, little skill training or rehearsal;
coping options are generic lists (exercise, talk to someone) with no if-then
plan; craving coping relies on avoidance + thought stopping (no urge surfing,
delay/distract, challenging thoughts about using, refusal skills); emotion
handouts lack cognitive restructuring, relaxation steps, problem solving;
motivation set lacks core MI tools (decisional balance, importance/confidence
rulers, values) and IC 2A/3A/3B are program-logistics forms (attendance,
signatures) that don't transfer to standalone use; RP 22 is diffuse (11 items,
many topics); ERS 8 is 12-step, not CBT; shaming/contradictory language in
ERS 2B/3B ("persisting in these emotions is deciding to stay addicted") and RP
18; abstinence-only, stimulant-specific, counselor-mediated.

Implication: use Matrix for format/structure (checklists, ratings, examples,
psychoeducation interleaved with questions, recognize -> apply -> plan), but
draw skill content from CBT manuals in the store (coping & social skills,
Carroll cocaine CBT, CBI, MATCH) and require each activity to include one
practicable skill + a concrete plan.

### MATCH Vol. 3 (CBT Coping Skills, Kadden et al. 1995; `manuals/match03_redact.pdf`) vs Matrix

What it is: a *therapist* manual for 12-session individual CBT for alcohol
(social learning theory; skill deficits; functional analysis/ABC). Session
format: rationale -> skill guidelines -> modeling -> role play -> practice
exercise (homework) + client reminder sheet. Many sessions are only *diffs*
against Monti et al. (1989) "Treating Alcohol Dependence" (e.g., problem
solving, drink refusal, assertiveness reminder sheets say "retained as in
Monti et al."), so core content for those is absent from this PDF.

Most useful client-facing material in it:
- Self-Monitoring Record (trigger / thoughts+feelings / behavior / + and -
  consequences).
- Session 2 Cravings: urges-as-waves rationale; strategies (avoid triggers,
  distraction, talk it through, **urge surfing in 3 steps**, challenge
  self-talk with stock challenges); craving plan exercise; reminder sheet;
  **Daily Record of Urges with a worked example** (situation, 1-100
  intensity, coping used, how it worked).
- Session 3 practice exercise: benefits of not drinking / negative
  consequences / stumbling blocks -> pocket card + 1-10 commitment rating
  (decisional-balance-lite; useful for motivation).
- Session 6 Personal Emergency Plans (high-risk situation: leave, delay 15
  min, challenge thoughts, distract, recall successes, call list; lapse plan
  that counters guilt/abstinence-violation).
- Session 7 Seemingly Irrelevant Decisions (decision chains; "not planning
  means planning to drink").
- Negative Moods: **Three A's (Aware, Answer, Act)**, thinking-errors table
  with examples, 20 Socratic questions, behavioral activation steps +
  "blocks to action", 4-question practice worksheet.
- Also: social-support circle diagram, assertiveness cognitions (worst case,
  probability, catastrophe, rules), 5-step problem solving, constructive
  criticism formula.

Comparison: Matrix = engaging client *page* (formats, plain language,
examples) but awareness-heavy; MATCH = CBT *mechanism* (skill steps, practice,
self-monitoring, if-then plans) and alcohol-specific, but therapist-facing,
higher reading level, plain formats, some dated/offensive examples (Cher,
weight/"fat and ugly", gender aside) and "alcoholic"/"stinking thinking"
language. Motivation is thin in both (MET manual, likely match02, is the
better motivation source). Working target: Matrix-style page + MATCH-style
skill steps + worked example + practice/if-then plan.

RAG implications: much of MATCH 03 is trial/therapist procedure (attendance,
supervision, job club logistics) and "diff" text that will retrieve as noise;
consider tagging chunks by type (client-facing / skill content / therapist
procedure / admin) or curating. Check whether `coping_and_social_skills.pdf`
is the Monti et al. book (would supply the missing content).

## Decisions made

- 2026-12-03: User wants to start simpler and discuss design before building.
- 2026-12-03: First focus is prompt engineering for generic activities, with
  Matrix handouts as the quality benchmark (benchmark choice now under review,
  see below).
- 2026-12-03 (John): Design principles for activities:
  - Keep the strengths of Matrix (engaging, accessible page) and MATCH/CBT
    (specific skill training), fix the weaknesses of both.
  - **No stigmatizing or shaming language** (very important).
  - **Goal-neutral**: appropriate for abstinence *or* harm reduction goals.
  - Purpose: a homework-style handout given to a patient to **practice a
    skill**, with enough content to **teach** the skill.
  - Format varies by topic/skill.
  - Skill content modeled on CBT and **mindfulness-based relapse prevention
    (MBRP)**, not limited by Matrix's awareness-only approach.

## Flagged for in-depth discussion

- **Benchmark / control condition.** Is Matrix the right comparison? John
  wonders if a better control set is needed. Initial thoughts from assistant:
  beating a set we already judge flawed isn't very informative, and length /
  format differences confound comparisons. Candidate controls: (a)
  expert-written activities to the same spec (e.g., by Jacki / clinicians);
  (b) published CBT/MBRP worksheets lightly adapted to the spec; (c) same
  model + prompt with no retrieval (tests value of RAG); likely more than one.
  Evaluate with blinded clinician ratings on a shared rubric.

## Open questions

### Posed to John and Jacki at end of session 1 (awaiting answers)

1. **Homework vs one sitting.** Current prompt says "Do not ask user to return
   to the activity at a later time," which conflicts with homework-style
   practice (e.g., a week of urge logging). Can activities span days? Will a
   clinician assign/review them, or are they standalone?
2. **Delivery medium.** Printed page, phone/app screen, or both? Sets length
   and which formats (logs, tables, ratings) are viable.
3. **Skill list.** Curated skill list per topic, or let the model choose?
   Assistant leans curated. Starter sketch:
   - Craving: urge surfing, delay-and-distract, benefits/costs reminder card,
     challenging permission-giving thoughts, high-risk situation planning,
     refusal skills.
   - Emotion regulation: Three A's (aware/answer/act), problem solving,
     pleasant-activity scheduling, paced breathing, MBRP SOBER breathing space.
   - Motivation: values clarification, decisional balance,
     importance/confidence rulers, change plan.
4. **MBRP source.** No MBRP manual (Bowen, Chawla & Marlatt) in the store. Is
   there one that can legally be added? Same for any ACT/DBT material.
   Otherwise mindfulness content is ungrounded.
5. **Goal-neutral wording + safety.** Is "your drinking goal" / "drinking less
   or not at all" acceptable? Generic handouts probably should not suggest
   specific drink limits (contraindications: pregnancy, liver disease,
   medications); leave targets to clinician?
6. **Language standard.** Adopt an existing guide (e.g., NIDA/NIAAA "words
   matter") or have the assistant draft a preferred/avoid term list?
7. **Population and reading level.** AUD only or other substances?
   Treatment-seeking vs post-treatment recovery? Keep grade 8 target?
8. **Citations.** On the patient-facing page, or tracked as internal
   provenance (retrieved chunks logged with each output)?

### Longer-term

- What form will patient personalization / current-risk input take (structured
  risk scores from a prediction model, demographics, treatment history, free
  text)?
- Which LLM / credentials will be used going forward (Azure OpenAI as in current
  script?) and from which machine (current creds path is Windows).

## Next steps

1. Get answers to open questions 1-8 (especially 1-3).
2. Dedicated discussion of benchmark / control condition and an evaluation
   rubric.
3. Draft a curated skill list per topic and a preferred/avoid terminology list
   for John and Jacki to edit.
4. Rewrite `system_prompt.md` around the agreed design principles.
5. Source review still to do: `match02_redact.pdf` (likely MET; motivation
   source); check whether `coping_and_social_skills.pdf` is Monti et al.
6. Later: address code issues (embeddings, provenance logging, fresh chat per
   activity, `here::here()`, creds path, `activity_generation.R` still reading
   old `system_prompt/` folder).

## Assistant working notes

- PDFs were read by extracting text with `pdftotext -layout` into the
  session's scratch directory (not persisted). Re-extract as needed; output is
  readable, though margin headings in MATCH appear inline with body text.
- Project memory (`~/AGENTS.md`): ask before writing files other than this
  handoff; only write data to `~/tmp`; never overwrite existing files without
  being asked; no file deletion.

## Session log

### 2026-12-03
- Reviewed existing `rag_test/` code and documented state + issues above.
- Created this handoff file.
- Read `matrix_redact.pdf` in full; documented what makes the handouts good and
  how current outputs fall short (see "Current focus").
- User moved prompt to `system_prompt.md`; selected 3 topics (motivation,
  craving, emotion regulation) with Matrix exemplars. Assessed exemplars.
- Read MATCH Vol. 3 (CBT) and compared with Matrix.
- John set design principles (non-stigmatizing, goal-neutral, homework-style
  skill practice that also teaches the skill, varied formats, CBT/MBRP skills)
  and raised the benchmark question. Assistant posed 8 open questions.
- Signed off. No code or prompt changes this session.
