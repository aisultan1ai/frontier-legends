# H (environment) step 1: plan ready, waiting for approval
- Plan: frontier-legends/docs/dev-notes/sessions/H-environment.md
- Current-state screenshots: concepts/18-environment/current/ (8 jpgs)
- Studio was not changed (Edit mode, read-only queries and captures only).
- For G: 11 models listed in the plan's "3D models needed from G" table (~44 credits). #1 training_dummy goes to ServerStorage.Assets.Monsters.training_dummy (MonsterService picks it up with no code change).
- For B (FYI): MonsterService rays respect CanCollide and hit water, so H keeps decor non-collidable and water out of spawn radii.
