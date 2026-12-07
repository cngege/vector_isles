# Converge Archive Index

## Decision

- value: 可执行
- type: reviewer-verdict
- event: [event](evidence/events/00000003-7754406a-67fa-466a-a714-84390863e14f.json)

## Integrity & Threat Boundary

- schema: `converge.archive 1.0`
- status: archived only when this directory is under the canonical done root and `check` reports valid
- guarantee: archive-time internal consistency, structural integrity, and traceable declared provenance
- does not guarantee: historical truth or resistance to a same-permission writer rewriting the whole archive and Git history

## Degradations

- model-provenance:configured
- permissions:acl-confidentiality-not-verified

## Revision Timeline

- current: r1

## Event Timeline

- 0001 `invocation-started` [f5c50001-3af2-4b3a-b86f-4a83b8ea00b1](evidence/events/00000001-f5c50001-3af2-4b3a-b86f-4a83b8ea00b1.json)
- 0002 `invocation-terminal` [965d52ee-9be8-45a9-b942-0a3206f87175](evidence/events/00000002-965d52ee-9be8-45a9-b942-0a3206f87175.json)
- 0003 `terminal-decision` [7754406a-67fa-466a-a714-84390863e14f](evidence/events/00000003-7754406a-67fa-466a-a714-84390863e14f.json)

## Model Provenance

- `f5c50001-3af2-4b3a-b86f-4a83b8ea00b1` invocation-started: requested=unavailable; resolved=unavailable; evidence=pending; source=pending; reason=none
- `965d52ee-9be8-45a9-b942-0a3206f87175` invocation-terminal: requested=unavailable; resolved=unavailable; evidence=configured; source=cli_argument; reason=backend-does-not-expose

## Artifact Provenance

- none

## Auxiliary Evidence (non-event-derived)

Imported and hash-verified, but not part of the event graph and not carrying any provenance
claim — see `EVIDENCE_RESERVED_SUBDIRS` in the Archive Contract for what *is* event-derived.

- none

## Residual Risks

- same-writer-rewrite-undetectable

## Next Reads

- [Final round](round-1.md)
- [Retrospective](retrospective.md)
- [Terminal decision evidence](evidence/events/00000003-7754406a-67fa-466a-a714-84390863e14f.json)
