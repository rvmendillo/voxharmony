---
name: VoxHarmony Studio
description: A calm studio for one voice. Indigo to purple, native controls, every harmony voice with its own colour, symbol and name.
status: final
updated: 2026-12-23
colors:
  surface: '#FFFFFF'
  surface-raised: '#F4F2FB'
  ink: '#1B1826'
  ink-secondary: '#5D586E'
  brand-indigo: '#4F46C8'
  brand-purple: '#8E3BC4'
  lead: '#4F46C8'
  voice-1: '#B4430A'
  voice-2: '#0B7468'
  voice-3: '#B8235F'
  voice-4: '#4B7510'
  danger: '#C4271B'
  surface-dark: '#17151F'
  surface-raised-dark: '#221F2E'
  ink-dark: '#F4F2FB'
  ink-secondary-dark: '#B6B0C8'
  brand-indigo-dark: '#8F88FF'
  brand-purple-dark: '#C98BF2'
  lead-dark: '#A9A3FF'
  voice-1-dark: '#FFB27A'
  voice-2-dark: '#5FE0CF'
  voice-3-dark: '#FF9CC2'
  voice-4-dark: '#BCE36B'
  danger-dark: '#FF8A7F'
typography:
  title:
    note: 'iOS Title 2, bold'
  section:
    note: 'iOS Headline'
  body:
    note: 'iOS Body'
  meta:
    note: 'iOS Caption, secondary ink'
  number:
    note: 'iOS Caption or Body with monospaced digits'
  brandline:
    note: 'iOS Caption 2, bold, letter spacing 1.6'
rounded:
  sm: 8px
  md: 14px
  lg: 22px
spacing:
  '1': 4px
  '2': 8px
  '3': 12px
  '4': 16px
  '5': 24px
components:
  card:
    background: '{colors.surface-raised}'
    radius: '{rounded.lg}'
    padding: '{spacing.4}'
  button-primary:
    background: '{colors.brand-indigo}'
    radius: '{rounded.md}'
  note-lead:
    fill: '{colors.lead}'
    radius: '{rounded.sm}'
  note-voice:
    fill: '{colors.voice-1}'
    radius: '{rounded.sm}'
  chip:
    background: '{colors.surface-raised}'
    radius: '{rounded.md}'
---

# VoxHarmony Studio — Design

## Brand & Style

VoxHarmony Studio is one singer's private studio. It keeps the face of 0.3.0: the `waveform.and.mic` mark on an indigo-to-purple tile, the line "VOXHARMONY STUDIO", the promise "Your voice. Your harmony language." and the signature "by Rey". The gradient belongs to the mark, the app icon and the top of the first screen. Everything else is quiet, so the notes carry the colour.

## Colors

- **Indigo and purple** are the brand. `{colors.brand-indigo}` is also the one accent for buttons, sliders and selection.
- **Lead** is the singer. It is always indigo.
- **Voice 1 to voice 4** are harmony voices, in the order a style lists them. A voice also has a symbol and a name everywhere it appears, so colour never carries the meaning alone.
- **Danger** is for deleting and for a running recording. Nothing else is red.

Every ink, brand and voice colour reaches at least 4.5:1 on both surfaces, in light and dark.

## Typography

The system font and its text styles, so Dynamic Type works everywhere. Numbers that change while playing use monospaced digits. The only styled text is the brand line.

## Layout & Spacing

Spacing is 4, 8, 12, 16 or 24 points. Side margins are 16 points. Cards are stacked 16 points apart. On a wide screen the note view keeps the left side and the controls the right.

## Elevation & Depth

Two levels: the surface and raised cards. No shadows. The transport bar uses the system's bar material.

## Shapes

Cards are 22 points round, controls 14, notes 8 or half their height when that is less.

## Components

- **Note block:** a rounded bar at its pitch and time, in a light tint of its voice colour with a thin edge, so that the pitch line shows on it. Harmony voices carry the voice symbol at their first note in view. The solfège label sits above the block.
- **Pitch trace:** a 2-point line in the lead colour through the note blocks, drawn only where there was a clear pitch. The tuning of the singer is taken out, so a well-sung note runs through the middle of its block.
- **Time lines:** a thin line at each beat, a stronger one at each bar, and a dotted line at every do.
- **Chord chip:** the chord name in bold, inside a tinted capsule. A dotted outline means the app is unsure.
- **Style card:** symbol, name and one line that says what the listener hears. A check mark shows the choice.
- **Voice strip:** symbol, name, level slider, pan slider, Mute and Solo.
- **Level history:** the last seconds of loudness as thin bars that move to the left. Bars within 1 dB of full scale turn to `{colors.danger}`, and the text says "Loud. Move back a little."

## Do's and Don'ts

| Do | Don't |
|---|---|
| Use system controls and symbols | Draw knobs, screws or fake hardware |
| Give each voice a colour, a symbol and a name | Tell voices apart by colour alone |
| Keep the gradient for the brand | Put gradients behind text or notes |
| Say how sure an estimate is | Show an estimate as a fact |
