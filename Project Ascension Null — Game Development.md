# Project Ascension: Null — Game Development

I want you to work on developing **Project Ascension: Null**, using the project document I have provided as the primary design and feature specification.

Your task is to examine the document carefully, understand the intended game, and then work on implementing the features and systems described in it.

## 1. Understand the project first

Before making changes:

- Read the entire project document, not just individual sections.
- Understand the game's premise, characters, story, prologue, gameplay structure, technical requirements, visual direction, and planned mechanics.
- Pay particular attention to the features and requirements I have explicitly written down.
- Understand how the different systems are supposed to work together.
- Inspect the existing project and its codebase to understand its current architecture, technologies, implemented features, and limitations.

The document is the source of truth for the intended design.

Do not replace my ideas with your own interpretations or redesign systems simply because you prefer a different approach.

## 2. Implement the documented features

Work on the features described in the document, including the relevant:

- Visual novel systems.
- Dialogue and textbox systems.
- Character presentation and interactions.
- 3D exploration.
- 2.5D room exploration.
- Environmental interactions.
- User interface and menus.
- Story progression.
- Investigation mechanics.
- Class Trial mechanics.
- Audio and visual presentation.
- Other gameplay systems specified in the document.

Do not assume that every feature needs to be implemented immediately. Prioritize a stable, functional foundation and build upon it progressively.

## 3. Visual novel implementation

Pay particular attention to the visual novel aspects of the game.

Implement the dialogue presentation, character visuals, scene transitions, and other VN-related functionality according to the document.

The VN system should integrate naturally with the game's exploration systems. It should not feel like a completely separate game.

Make sure the dialogue system is flexible enough to support different characters, expressions, dialogue sequences, narration, internal thoughts, and story events.

Preserve the specified text-color conventions:
- White: spoken dialogue.
- Blue: protagonist's thoughts.
- Orange: important information.
- Green: out-of-character information.

Do not introduce unnecessary visual or narrative conventions that contradict the document.

## 4. Code quality and architecture

I want this to become a functional, maintainable game rather than a collection of disconnected prototypes.

- Use modular, reusable systems.
- Keep scripts and responsibilities organized.
- Avoid unnecessary duplication.
- Make systems communicate properly.
- Use sensible naming conventions.
- Avoid hardcoding things that should be configurable or data-driven.
- Make sure new features do not break existing functionality.
- Handle errors and edge cases appropriately.
- Keep performance in mind.

If a system needs to support additional characters, scenes, dialogue, or content later, design it so that expanding it is straightforward.

## 5. Work incrementally

Do not attempt to implement the entire game in one enormous change.

Instead:

1. Inspect the existing project.
2. Compare the current implementation against the document.
3. Identify what already exists, what is incomplete, and what is missing.
4. Establish implementation priorities and dependencies.
5. Implement a coherent feature or system at a time.
6. Test the implementation.
7. Fix problems before moving on.
8. Keep track of completed and remaining work.

Prioritize features that other systems depend on. For example, establish the underlying dialogue and scene-management systems before building large amounts of story content on top of them.

## 6. Important restrictions

- Do not invent story content, character details, mechanics, or major design decisions that are not established in the document.
- Do not silently change established terminology or mechanics.
- Do not remove existing functionality without a good technical reason.
- Do not create placeholder implementations and present them as finished features.
- Do not sacrifice functionality for visual appearance.
- Do not unnecessarily simplify complex systems described in the document.
- Do not assume that something is implemented just because it is described in the document.
- If a requirement is ambiguous, explain the ambiguity and ask me before making a major design decision.
- If a feature cannot be implemented as specified, explain why and propose the closest appropriate solution.

You may make reasonable technical decisions about implementation details, architecture, and internal organization, provided they do not change the intended game design.

## 7. Communication and progress reporting

Before starting implementation, give me:

- Your understanding of the project.
- An overview of the existing codebase.
- A breakdown of the documented features.
- What is already implemented.
- What needs to be implemented.
- Any technical problems or ambiguities you identify.
- A recommended implementation order.

After that, begin working on the highest-priority tasks rather than stopping at the planning stage.

When you finish a task, explain:

- What you implemented.
- Which files you created or modified.
- How the implementation works.
- What I should do to test it.
- What remains incomplete.

Keep the project document and the actual implementation consistent.

## Overall goal

I want you to help me develop the game described in my document, not a different game inspired by it.

Treat the document as the design blueprint. Your job is to translate those ideas into a cohesive, polished, functional implementation while preserving the original vision of **Project Ascension: Null**.