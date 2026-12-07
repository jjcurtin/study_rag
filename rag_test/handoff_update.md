# RAG Activity Generation: Technical Addendum — 2026-12-07

## Proposed upgrade: hybrid keyword and semantic retrieval

**Status:** Proposed, not implemented or tested. This addendum updates the
retrieval issue identified in session 1 and the outstanding technical work in
session 2. The previous handoffs are preserved below.

### Current limitation and rationale

- `manual.duckdb` was built with `embed = NULL` and an FTS/BM25 index only.
  Retrieval is therefore keyword-based. Increasing `top_k` to 14 does not
  enable semantic retrieval.
- Add embeddings and a vector similarity search (VSS) index while retaining
  the FTS index. BM25 is useful for exact clinical terminology; semantic
  retrieval may better connect participant descriptions with relevant clinical
  concepts expressed differently in treatment manuals.
- Use Azure OpenAI `text-embedding-3-small` (or the corresponding Azure
  deployment name) as the proposed embedding model. The deployment must
  exist and be accessible; the chat model deployment alone is insufficient.
- Build a separate `manual_hybrid.duckdb` for comparison. Do not overwrite
  the existing keyword-only store. Keep the source corpus and chunking
  parameters constant initially to isolate the retrieval change.

### Implementation plan

1. In `rag_generation.qmd`, check `packageVersion("ragnar")` and confirm
   `embed_azure_openai()` is available. Set Azure credentials securely in
   environment variables (including in any later session that opens the
   store). Do not persist the API key in the embedding function or store.
2. Test the Azure embedding endpoint before rebuilding the corpus:

   ```r
   test_embedding <- ragnar::embed_azure_openai(
     x = "Managing alcohol cravings",
     model = "text-embedding-3-small"
   )
   dim(test_embedding)  # expected 1 x 1536 with default dimensions
   ```

   `model` must match the actual Azure deployment name. Configure
   `AZURE_OPENAI_ENDPOINT` and `AZURE_OPENAI_API_KEY` securely; use the
   base resource endpoint expected by Ragnar, not a chat completions URL.
3. Create a new store with an embedding function that reads credentials
   at runtime (rather than capturing credential values):

   ```r
   store <- ragnar_store_create(
     "manual_hybrid.duckdb",
     embed = function(x) ragnar::embed_azure_openai(
       x, model = "text-embedding-3-small"
     ),
     overwrite = FALSE
   )
   ```

4. Reuse existing PDF extraction and Markdown chunking
   (`target_size = 1600`, `target_overlap = 0.2`). Insert the chunks using
   `ragnar_store_insert(store, chunks)`; the configured embedding function
   generates embeddings automatically. Build both indexes after insertion:

   ```r
   ragnar_store_build_index(store, type = c("vss", "fts"))
   ```

   Rebuild indexes after adding further chunks.
5. In `activity_generation.R`, connect to the new store and register the
   retrieval tool once on the chat object:

   ```r
   store <- ragnar_store_connect("manual_hybrid.duckdb")
   ragnar_register_tool_retrieve(chat, store, top_k = 14)
   ```

   The high-level `ragnar_retrieve()` combines BM25 and VSS results when
   both are available. `top_k` is per method: 14 may yield up to 28 chunks
   before deduplication and any applicable overlap merging. Results are not
   jointly reranked by default. Reassess retrieval volume and relevance
   before finalizing `top_k` for the study.

### Validation and remaining work

- Compare keyword-only, semantic-only and hybrid retrieval using identical
  queries on the same hybrid store before testing generated activities:

  ```r
  query <- "Managing the desire to drink when overwhelmed"
  ragnar_retrieve_bm25(store, query, top_k = 5)
  ragnar_retrieve_vss(store, query, top_k = 5)
  ragnar_retrieve(store, query, top_k = 5)
  ```

- Inspect clinical relevance, coverage, duplication and context burden across
  craving, motivation and emotion regulation. Compare with the original
  keyword-only baseline; do not assume hybrid retrieval is superior without
  testing. Record model/deployment, package version, index types and `top_k`.
- Programmatic retrieval logs and source metadata remain outstanding.
- No changes to the R scripts, stores, or system prompts were made in this
  addendum. Azure credentials, installed package version and deployment
  availability have not been verified locally. Code is a proposed starting
  point, not an executed pipeline.

Ragnar documentation (checked 2026-12-07):
- https://ragnar.tidyverse.org/reference/embed_azure_openai.html
- https://ragnar.tidyverse.org/reference/ragnar_store_build_index.html
- https://ragnar.tidyverse.org/reference/ragnar_retrieve.html

---

# RAG Activity Generation: Handoff Notes — Session 2

Last updated: 2026-12-07 (end of session 2)

This update supersedes the status and next steps at the top of the 2026-12-03
handoff. The complete original handoff follows below, unchanged, as a historical
record. Read this update first.

## Where we left off (read this first)

- Session 2 focused on resolving activity design requirements, discussing the
  benchmark/control condition, and rewriting the system prompt.
- **Created `system_prompt_update.md` (Version 2)** as a separate file. The
  original `system_prompt.md` (Version 1) remains unchanged. The new prompt is
  ready for initial testing but has not yet been run in the RAG pipeline.
- Resolved the first three open design questions from session 1: one-sitting
  completion, printable interactive worksheets delivered via Qualtrics, and
  model-directed selection of therapeutic skills.
- Matrix remains a useful format/quality exemplar; a Matrix-only experimental
  control is under reconsideration. Discussed a multi-source manual-derived
  control bank and stratified activity assignment, but neither is finalized.
- Next priority: test generic activities using Version 2 before developing the
  personalization input or making major retrieval/store changes.
- No R scripts, retrieval store, or other original project files were changed
  in this session. No new activities were generated or evaluated using V2.

## Decisions made (2026-12-07)

### Q1. Homework vs one sitting — resolved

- Each activity should be independently completable in a single sitting, with
  sufficient psychoeducation and instruction to understand and apply the skill
  without prior clinician instruction or subsequent clinician involvement.
- Distinguish **completing the worksheet** from **implementing the skill**.
  Skills may be practiced repeatedly or applied in daily life after completion;
  participants can develop a future coping plan during the activity. The
  worksheet itself must not require returning later, waiting for a future
  event, or collecting information across multiple days.
- E.g., a participant can practice urge surfing now and plan how to use it
  during future cravings, but a week-long urge diary is not a suitable
  standalone study activity in its original form.
- Exact duration and length are not settled; V2 uses provisional targets.

### Q2. Delivery medium and format — resolved

- For the current study, administer the activities interactively through
  Qualtrics. This is the delivery medium, not the defining activity format.
- Retain **printable, interactive, worksheet-style** activities, in the spirit
  of Matrix handouts. The same content should work on paper or as a digital
  survey, with sufficient instructions and clear response opportunities.
- Allow variation in response formats: open-ended text, checklists, multiple
  choice, numerical ratings, tables/charts, scenarios, guided practice, and
  planning exercises. Do not default to a fixed number of fill-in blanks.
- Allow variation in educational sequence and layout: instruction-led,
  discovery/reflection-led, scenario-led, experiential, etc. Psychoeducation,
  examples, instructions, and response components may be interspersed.
- Activities must not depend on digital-only conditional branching, automated
  feedback, or dynamic interactions. Broader digital therapeutics applications
  can be explored later without changing core clinical requirements.
- V2 defaults to Markdown and permits other requested technical output formats.
  This is separate from varying the worksheet's pedagogical or response format.
  A structured JSON/Qualtrics rendering pipeline has not been implemented.

### Q3. Curated skill list vs model selection — resolved in principle

- Allow the model to select a clinically appropriate skill, concept, or
  strategy from retrieved materials based on the requested therapeutic
  objective. Do not require a clinician to specify or fine-tune the skill for
  every generation.
- Start with autonomous selection and inspect the resulting range and quality
  of skills. V2 does not contain a hard-coded skill bank.
- A curated skill bank, taxonomy, or stronger constraints may be useful later
  if selection proves repetitive, poorly grounded, or clinically inappropriate;
  implementation of such a bank is not decided.

### Role definition — agreed wording

> You develop clinically grounded, interactive, printable, worksheet-style therapeutic activities for individuals seeking to change their alcohol use. Activities should help participants understand, develop, and practice skills that support their individual recovery goals.

Jacki requested shortening the earlier proposed role definition and explicitly
retaining both worksheet-style and printability. The role is activity developer,
not a clinician providing ongoing treatment. Detailed design requirements belong
in the subsequent sections.

## Benchmark / control condition discussion (not finalized)

Question raised in session 1: is Matrix alone an appropriate comparison for
RAG-generated therapeutic activities? Session 2 discussed the strengths and
limitations of a Matrix-only comparator and alternatives using multiple manuals.

### Matrix vs other clinical manuals

- Matrix provides recognizable, published clinician-developed client handouts,
  accessible psychoeducation, varied response formats, and a reproducible
  stimulus set. It is a strong format exemplar but not necessarily the best
  stand-alone clinical benchmark for all three domains.
- Limitations include stimulant-specific framing, abstinence assumptions, dated
  or stigmatizing language, clinician/group dependence, awareness exercises
  without explicit skill rehearsal, and motivation activities that sometimes
  measure treatment engagement rather than motivation to change drinking.
- MATCH Vol. 3 is alcohol-specific and has stronger CBT skill instruction and
  practice (e.g., urge surfing, Three A's, coping plans), but is predominantly
  therapist-facing. Some homework assumes prior sessions or spans multiple
  days; some material refers to Monti et al. rather than reproducing it.
  Motivation is relatively thin in both Matrix and MATCH 03.
- MATCH 02 (MET) and TIP 35 are candidate motivation sources; their suitability
  as sources of standalone control activities still needs review.

### Candidate multi-source control bank

A possible alternative is a curated bank of manual-derived activities, with a
shared operational definition of a control activity rather than a requirement
that all controls originate from a single manual. This could preserve clinically
credible comparators while reducing dependence on one manual's particular
strengths, weaknesses, and population. It would not establish that the bank is
representative of all clinician-developed activities.

Proposed selection and adaptation approach:

- Purposively select established clinical manuals relevant to alcohol/SUD
  treatment; define eligibility criteria for individual activities in advance.
- Cover the three target domains (craving, motivation, emotion regulation).
  Where feasible, avoid perfectly confounding source manual with domain, but
  prioritize clinical appropriateness over forced source balance.
- Adapt materials using documented rules: preserve the therapeutic mechanism,
  update stigmatizing/outdated wording and recovery-goal framing, make
  therapist-dependent instructions self-contained, and convert multi-day
  tasks to single-sitting activities where feasible without losing the skill.
- Match conditions on relevant broad design requirements (domain, target
  population, goal-neutrality, accessible language, printable/Qualtrics
  presentation, single-session completion, approximate duration and response
  burden). Exact skills, word counts, or layouts need not be identical unless
  the experimental question requires that level of matching.
- Distinguish verbatim published handouts from format-only adaptations,
  substantive adaptations, and entirely new expert-written activities.
  If substantially adapted, describe the comparator as manual-derived or
  adapted clinician-developed, not as an unmodified published worksheet.
- Document source, original activity, and all changes. Consider independent,
  blinded clinical review of both control and RAG activities against a shared
  rubric and prespecified criteria; avoid cherry-picking favorable examples.

The assistant favored this general adaptation approach over a strict Matrix-only
control, but the team has not selected the control sources, adaptation level,
review procedure, or final stimuli. Matrix can remain in the candidate bank.

### Should participants receive randomized control activities?

Discussed three options: fixed activities for everyone, unrestricted random
sampling from a bank, and **stratified random sampling by domain**. The latter
was the assistant's proposed approach for balancing stimulus variability with
coverage of the three domains.

- Illustrative implementation: curate 4-6 eligible controls per domain (12-18
  total), then randomly assign one craving, one motivation, and one emotion
  regulation control per participant. This is an example, not a power-justified
  or approved bank size.
- Assuming the existing two-batch design (three manual-derived and three
  personalized RAG activities), ensure each participant sees the same domain
  coverage in both batches. Assign control stimuli independently of the label
  manipulation, counterbalance batch order, and consider randomizing activity
  order within batches. All of these implementation details remain proposals.
- Log activity ID, source manual, domain, adaptations, and presentation order.
  In Qualtrics, aim for approximately balanced exposure to bank items.
- Reusing control stimuli introduces stimulus-level variability and clustering;
  generalizing beyond the particular worksheets requires attention to stimulus
  sampling and analysis (stimulus-as-fixed-effect issue). RAG outputs may be
  unique to participants, so the two conditions can have asymmetric stimulus
  structures. Revisit the statistical model and power with the final design.

### Interpretation of the experimental contrast

A personalized RAG condition versus a generic manual-derived control compares
packages of features (generation approach, personalization, potentially skill
and wording differences). It cannot by itself isolate effects of RAG, AI
versus human authorship, or personalization. The stated-source label
manipulation is a separate factor (accurate vs inaccurate AI/clinician labels
across the two batches). A no-retrieval LLM comparison or other factorial
controls would address different questions and are not currently decided.

Also discussed whether the manual sources used for controls should remain in
the RAG corpus. Options include retaining them and monitoring overlap, excluding
specific comparator passages, or holding out entire manuals. Retaining source
manuals is compatible with a goal of generating adaptations of established
clinical material, but near-verbatim overlap may compromise the contrast.
No corpus exclusions or modifications were made.

## System prompt engineering: Version 2

Reviewed the actual original `system_prompt.md` and created a revised prompt
as `system_prompt_update.md` (separate file, original preserved). The design
shift is from rigid surface-form restrictions to therapeutic objectives,
clinical grounding, usability, and accessibility. The exact new instructions
are in the V2 file; the summary below is not a substitute for it.

| Area | Version 1 | Version 2 |
|------|-----------|-----------|
| Role | Short printable SUD recovery worksheets | Clinically grounded, printable interactive alcohol-focused therapeutic worksheets |
| Retrieval | Broad search; combine sources; failure only if no recovery-related material | Select skill based on sources; targeted follow-up when needed; combine only if coherent; require adequate clinical grounding |
| Psychoeducation | 5-10 sentences / 250-450 chars, few sentences at most elsewhere | Meaningful explanation, relevance, concrete examples, adequate independent instruction |
| Scope | 1,000-2,500 chars, one or two actions | One primary therapeutic objective, multiple coherent steps permitted; provisional 250-500 words |
| Response formats | 2-4 requested fill-in blanks; minimal Markdown | Flexible worksheet formats and clear response spaces; Markdown default |
| Completion | No return to activity | Single sitting, later application/practice allowed |
| Tone | Grade 8, warm, non-stigmatizing, no em dashes | Retain these; explicit autonomy support and goal-neutrality |
| Safety | No implication of ongoing support | Dedicated clinical safety and boundaries section |
| Personalization | Adapt to requested goal | Conditional use of provided participant information; no invented details |
| Citations | One line at end of worksheet | Separate research-facing source documentation, all used sources and available metadata |
| Quality check | No dedicated section | Check coherence, grounding, completeness, accessibility, printability, safety and attribution |

### Main clinical and retrieval changes

- Distinguish clinical grounding (the retrieved therapeutic concept or skill)
  from structural grounding (exercise formats/examples). A generic checklist
  alone does not adequately ground a new clinical technique.
- Broad retrieval -> select appropriate skill -> more targeted retrieval if
  needed -> generate. Retain at least one tool call and up to three searches
  for now. Adapt relevant adjacent material, but do not force synthesis across
  unrelated treatment approaches or reproduce source wording verbatim.
- Retain the literal failure token `NO_SOURCE_FOUND` for compatibility with the
  existing pipeline, but tighten its meaning to insufficient grounding for an
  appropriate activity after retrieval attempts.
- Activities should explain the concept, illustrate it, and enable meaningful
  reflection, skill practice, application, or planning. These are functional
  aims, not mandatory visible section headings or a fixed sequence. Motivation
  may appropriately involve exploring ambivalence or values rather than
  rehearsing a coping skill or committing to change.
- Use language appropriate to abstinence, reduction, harm reduction, and
  exploration of change. Do not assume treatment enrollment, readiness to
  change, or that the participant views drinking as a problem.
- Safety includes avoiding diagnosis, prescribed drinking limits, medication
  advice, unsupervised withdrawal/detoxification instructions, deliberately
  risky exposure, required trauma disclosure, guarantees, and claims that the
  worksheet replaces care or that the system monitors participants.

### Provenance and personalization

- V2 requests the therapeutic domain and selected skill/concept, document and
  section names, and available page/chunk identifiers, separately from the
  participant worksheet. This separation helps avoid source citations cueing
  actual authorship during the FYP label manipulation.
- Only cite retrieved AND used sources; never invent unavailable metadata.
  Programmatic retrieval logging is still necessary for auditability; the
  prompt cannot repair missing origin fields or independently verify citations.
- V2 includes conditional personalization rules so generic and personalized
  generation can use the same core instructions. Generic activities remain
  the current testing priority. A structured participant profile, integration
  into retrieval, and personalization assessment are not yet implemented.

### Provisional settings / points to review during testing

- 5-10 minute completion time and approximately 250-500 words of participant
  content are proposed starting targets, not empirically validated limits or
  separately finalized study parameters. Prioritize therapeutic completeness
  and response burden; pilot actual completion time and adjust as needed.
- Grade 8 reading level retained from V1; actual readability not tested.
- Three retrieval calls retained; assess sufficiency with the existing store.
- V2 requires a short title and written introduction; ensure the introduction
  does not lead to formulaic sequencing or crowd out other layouts.
- V2 permits related treatment approaches (including MI and MBRP) only when
  supported by retrieved material. No MBRP/ACT/DBT sources were newly added.
- The language, safety, goal-neutrality, personalization, and provenance
  sections are included in the working V2 draft. Detailed terminology guide,
  precise eligibility/population wording, clinical safety review and metadata
  implementation remain open for team review. The role is alcohol-focused for
  this study; applicability to broader SUD populations can be revisited.

## Remaining issues and next steps

1. Integrate V2 into the test pipeline without overwriting V1. Update the prompt
   loading path in `activity_generation.R` (session 1 noted the old folder
   reference), ideally allowing explicit selection of either version. The
   new file was created in the conversation workspace; incorporation into the
   study repo has not been verified.
2. Remove or revise legacy user-prompt instructions that impose 2-4 blanks,
   a one-page limit, or an action count, so they do not reintroduce the V1
   restrictions when testing V2. Use the same generic therapeutic objectives
   across versions for interpretable comparison; note differences in user
   prompts if they must change. Start fresh chat contexts for independent
   generations where feasible.
3. Generate a test batch across craving, motivation, and emotion regulation.
   Inspect therapeutic mechanism, actual grounding, instruction/practice,
   readability, goal-neutrality, clinical safety, format diversity, length and
   burden, print usability, and accuracy of source documentation. Record
   selected skills and failures. Review with John; revise prompt based on
   actual outputs, not just theoretical improvements.
4. Decide whether to curate skills or add further retrieval constraints based
   on observed performance. Review MATCH 02, TIP 35, the Monti-related source,
   and potential MBRP resources (with permissions as appropriate).
5. Continue the control discussion: choose comparator definition, sources,
   adaptation rules, selection/review rubric, bank size, assignment strategy,
   handling of overlapping retrieval materials, and analytic/power implications.
6. Address existing pipeline issues identified on Dec 3: embeddings/semantic
   retrieval, chunk metadata and retrieval logs, fresh chat per activity,
   duplicate tool registration, path and credentials housekeeping, and
   repository handling of manuals/store. No fixes implemented today.
7. Later: design structured personalization inputs and integration; test
   personalized activities and decide final study stimulus delivery/ratings.

## Session log

### 2026-12-07

- Continued from Dec 3 handoff; resolved single-session completion, delivery
  medium/printable worksheet design, and model-directed skill selection.
- Discussed Matrix-only versus multi-source manual-derived control activities,
  adaptation and eligibility criteria, domain-stratified random assignment,
  stimulus variability and the interpretation of the comparison. These remain
  proposals rather than finalized protocol decisions.
- Reviewed original system prompt, proposed a comprehensive revision, and
  shortened the role definition at Jacki's request. Explicitly restored
  printable worksheet-style language while retaining structural variability.
- Created `system_prompt_update.md` as Version 2 with ten sections. V1 remains
  intact. No R code, store changes, or V2 generation tests yet.
- Prepared this session's handoff update with the previous handoff preserved
  in full below.

---

# Previous handoff (2026-12-03; original, unchanged)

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
