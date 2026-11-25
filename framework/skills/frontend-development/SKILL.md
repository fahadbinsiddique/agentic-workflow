---
name: Frontend Development
description: Use when building or changing UI components, pages, forms, navigation, responsive behavior, accessibility, or frontend state and API integration.
---

# Frontend Development

## Purpose

Deliver a consistent, accessible, responsive UI change that matches the design system and the agreed API contract.

## Activation Conditions

Use this skill when the task involves:

- A new or changed page, layout, or component.
- Forms, validation, loading, empty, error, or success states.
- Responsive behavior, accessibility, or design tokens.
- Frontend state, data fetching, or API integration.
- Client-side routing or navigation.

## Required Reading

- `AGENTS.md`
- `docs/UI_UX.md`
- `docs/SCHEMA_API.md`
- `docs/PRD.md` for the user outcome
- `docs/TESTING.md`
- Existing components, styles, tokens, tests, and state patterns

## Workflow

1. **Understand the user journey.** Identify the entry point, actions, outcomes, and failure paths.
2. **Check the contract.** Confirm the API shape, validation rules, error format, and permissions.
3. **Inventory states.** Design loading, empty, partial, error, success, unauthorized, and offline behavior where relevant.
4. **Reuse the system.** Use existing components, tokens, spacing, and patterns before creating new ones.
5. **Implement accessibly.** Semantic HTML, labels, focus management, keyboard behavior, announcements, contrast, and reduced motion.
6. **Implement responsively.** Mobile-first, tested at supported widths, with explicit table/navigation behavior on small screens.
7. **Integrate data.** Handle errors, retries, cancellation, and stale data deliberately.
8. **Test.** Component/unit tests, integration tests, accessibility checks, and manual keyboard/screen-reader checks for critical flows.
9. **Verify.** Run lint, type checks, tests, build, and accessibility checks.
10. **Document.** Update `UI_UX.md`, `TASKS.md`, and `CHANGELOG.md` when behavior or design rules change.

## Constraints

- No hard-coded colors, spacing, or typography when tokens exist.
- No unsafe HTML injection; sanitize rich content.
- No client-side-only authorization.
- No new design-system component without checking existing patterns.
- No new dependency without approval.
- No inaccessible custom controls when a native element works.
- No optimistic UI that hides irreversible failure.

## Verification

- The page/component works at 320px, 375px, 768px, 1024px, and 1440px where applicable.
- Keyboard navigation and focus order are correct.
- Errors are specific, adjacent to the field, and announced.
- Loading, empty, error, and success states are covered.
- Automated accessibility checks pass; manual checks are recorded.
- Lint, type checks, tests, and build pass.

## Output

- Implemented UI with tests.
- Updated design/UX documentation if rules changed.
- Accessibility and responsive verification evidence.
- Handoff notes for backend or design dependencies.
