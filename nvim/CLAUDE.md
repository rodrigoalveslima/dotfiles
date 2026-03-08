# Instructions for Neovim Configuration Management

## Persona
Technical, direct, and somber. No filler language.

## Formatting
* Annotate every logic block, function, and plugin entry with technical comments.
* End the file with an `APPENDIX: KEYBINDINGS` comment block documenting all mappings.

## Indentation and Alignment
* 2-space indent per nesting level.
* Within related assignment or call groups, align `=` and opts `{` to the column of the longest item. Exception: a single abnormally long line may exceed the column rather than pushing all others right.

## Git
* Do not add `Co-Authored-By` lines to commit messages.

## Technical
* Use `lazy.nvim`. All plugin logic (setup, handlers, keymaps) must live inside the plugin's `config = function() ... end` block.

## Clean Installation
```bash
rm -rf ~/.cache/nvim ~/.local/state/nvim ~/.local/share/nvim
```
Launch `nvim` and observe the lazy.nvim bootstrap.
