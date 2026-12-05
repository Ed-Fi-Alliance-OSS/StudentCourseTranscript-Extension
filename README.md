# StudentCourseTranscript-Extension

[![OpenSSF Scorecard](https://api.securityscorecards.dev/projects/github.com/Ed-Fi-Alliance-OSS/StudentCourseTranscript/badge)](https://securityscorecards.dev/viewer/?uri=github.com/Ed-Fi-Alliance-OSS/StudentCourseTranscript)

An Ed-Fi extension to Data Standard 6.2 that proposes a new transcript model,
`StudentCourseTranscript`. It stores grades and transcripts for courses,
including courses taken in multiple parts.

## What the extension adds

The extension is published under the `EdFiX` namespace and adds two items.

- **`StudentCourseTranscript`** (domain entity): a student's result in a
  course, or in one part of a multi-part course, at the end of a term or
  school year. It is meant for historical and current-year records alike. It
  runs alongside the core `CourseTranscript` entity until implementations
  migrate.
  - Identity: the student academic record (school, school year and term) plus a
    `CourseTranscriptIdentifier`, a stable identifier that the source student
    information system generates.
  - Required: the course, the `CourseSequence`, the course attempt result and
    the credits earned.
  - Optional: the section, credits attempted, final letter and numeric grades,
    and the course title and alternative title. Also optional are the grade
    level when the course was taken, the method credit was earned, the repeat
    code, and an external education organization (or its name). Collections
    hold additional credits, alternative course codes, academic subjects,
    credit categories and partial course transcript awards.
- **`CourseSequence`** (descriptor): which part of a multi-part course a
  record represents.

The model sources are in [`package/`](package/).

## Status

This is a proposed model. Each pull request is checked by building the model
with MetaEd, generating ODS/API 7.3 C# code from it and compiling that code.
The build currently uses the published Data Standard 6.1 model, because
ODS/API 7.3 has no 6.2 core model to generate code against. It will move to
6.2 when an ODS/API release ships the 6.2.0 core model. See
[ADR 0001](docs/adr/0001-ci-ods-codegen-check.md).

## Contributing

See the [developer documentation](docs/developers.md) to build and test the
extension locally.

## Legal Information

Copyright (C) 2026 Ed-Fi Alliance, LLC. All rights reserved.

Licensed under the [Apache License, Version 2.0](LICENSE) (the "License").

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.

See [NOTICES](NOTICES.md) for additional copyright and license notifications.
