---
title: "VoxHarmony Studio UX system"
template: ux-system
status: final
created: 2026-12-23
updated: 2026-12-23
companions:
  - DESIGN.md
  - EXPERIENCE.md
sources:
  - ../prd-voxharmony/prd-voxharmony.md
  - "github.com/rvmendillo/portfolio, ios/VoiceHarmony/VoxHarmony/ContentView.swift"
---

# VoxHarmony Studio UX system

[DESIGN.md](DESIGN.md) holds the look, [EXPERIENCE.md](EXPERIENCE.md) the behaviour. They win over any picture or older screen.

## Design brief and foundation

The app extends the look of 0.3.0, which its owner asked to brand and has used. It is a native SwiftUI app for iPhone and iPad. System controls are the component library; DESIGN.md lists only what differs.

## Visual identity and tokens

Indigo to purple for the brand, indigo for the lead voice, four further colours for harmony voices. All pairs were computed: the lowest contrast is 4.92:1 (voice 4 on a raised light card).

## Information architecture

Two places, Takes and Studio, and six sheets. See `EXPERIENCE.md#information-architecture`. The five numbered cards of 0.3.0 became one Studio screen, because every step after the first is a choice the singer returns to.

## Component and state patterns

See `DESIGN.md#components`, `EXPERIENCE.md#component-patterns` and `EXPERIENCE.md#state-patterns`.

## Interaction and accessibility

See `EXPERIENCE.md#interaction-primitives` and `EXPERIENCE.md#accessibility-floor`.

## Key system flows

The three journeys of the PRD, UJ-1 to UJ-3, are in `EXPERIENCE.md#key-flows`.

## Artifacts and handoffs

No mock-ups: CI takes a screenshot of every screen on each push, and those are checked against these two files.
