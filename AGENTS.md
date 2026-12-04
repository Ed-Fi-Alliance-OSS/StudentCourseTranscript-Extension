# Agent instructions for StudentCourseTranscript-Extension

This repo is a MetaEd extension (namespace `EdFiX`) to Ed-Fi Data Standard 6.2
that adds a `StudentCourseTranscript` entity.

> **Temporary 6.1 build target:** the extension targets Data Standard 6.2, but
> `metaed-config.json`, `package.json`, `package-lock.json`, the C# project and
> `$StandardVersion` in `eng/Invoke-ExtensionBuild.ps1` build against the
> published 6.1 model, because ODS/API 7.3 (`Ed-Fi-ODS` `v7.3.2-patch1`) has no 6.2.0
> core model for CodeGen (see `docs/adr/0001-ci-ods-codegen-check.md`,
> Decision 2). Keep them at 6.1 and keep the docs saying 6.2 until an
> ODS/API release ships 6.2.0.

## Layout

- `metaed-config.json` builds two projects together: the Ed-Fi 6.2 core model
  (`node_modules/@edfi/ed-fi-model-6.2`) and this extension (`package/`,
  namespace `EdFiX`).
- Extension sources live in `package/`, one folder per MetaEd entity type:
  `package/Domain/`, `package/DomainEntity/`, `package/Descriptor/`. Add new
  entities in the matching folder (e.g. `package/Common/` for a `Common`).
- Core entities are referenced with the `EdFi.` prefix (e.g.
  `domain entity EdFi.Course`).
- Domain entities must be listed in the `Domain` file
  (`package/Domain/StudentCourseTranscriptModel.metaed`).

## Build / validation

```shell
npm ci        # install packages
npm start     # run the build; output is in package/MetaEdOutput/
```

- `npm start` exits non-zero when the build reports an error; use its exit
  code as the pass/fail check. Logs are JSON lines, and any
  `{"level":"error"...}` line describes a failure.
- CLI help: `node node_modules/@edfi/metaed-console/dist/index.js --help`
- CI also runs ODS/API CodeGen and compiles the C# extension
  (`eng/Invoke-ExtensionBuild.ps1`). Local setup and troubleshooting are in
  `docs/developers.md`. `README.md` describes the extension, not the
  developer workflow.
- When you finish a turn, a Stop hook (`.claude/hooks/metaed-build.mjs`)
  runs the build if `.metaed` files have uncommitted changes not yet built, so you do not need to
  run it yourself. A block means the build reported errors: fix them.

## MetaEd authoring conventions

Every property needs a constraint line, otherwise MetaEd fails to parse. Patterns
used in this repo:

- `is required`, `is optional`, `is optional collection`, `is part of identity`
- `descriptor`, `domain entity`, `common`, and `inline common` properties
- `role name` to disambiguate repeated types (e.g. two `EdFi.Credits`)
- `shared string` / `shared decimal` with `named` for a renamed reuse of a
  shared scalar
- `merge A.B with C.D` to align overlapping reference keys
- `max length` on strings

Make a small `.metaed` change, check the build output, fix errors, repeat.

## Documentation

- PRDs (`docs/prd/`) hold requirements only, with no implementation or test
  detail. ADRs (`docs/adr/`) hold architectural decisions and their
  rationale, not test outcomes.
- Test results (CI runs, manual checks) belong in PR comments and/or Jira.

## After editing

Run the `review-model-pr` skill (`/review-model-pr`) to review your MetaEd
changes against the Ed-Fi-Model checklist.
