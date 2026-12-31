# Play chicken animations from code

Chicken clips are exported from Blender into a Luau module, and the client moves the bones
itself instead of using an Animator. Roblox only plays an uploaded animation in experiences owned
by the account that uploaded it, and the place's owner is not the account that makes the art.
Uploading from the owner's account was the alternative. We gave up Animator features such as
priorities, which chickens don't need, so that anyone on the team can change an animation with a
commit.
