# Installer Hermes et Ollama

`installation/installer-hermes.ps1` installe [Hermes Agent](https://github.com/NousResearch/hermes-agent) sur Windows et le relie à Ollama.

## Avant
- [Ollama](https://ollama.com) installé, avec un modèle qui sait appeler des outils.
- Hermes exige 64K de contexte. Ollama ignore la demande de Hermes : il faut soit une variante du modèle avec `num_ctx 65536` (un `Modelfile`), soit `OLLAMA_CONTEXT_LENGTH=65536`.

## Réglages d'Ollama conseillés sur une carte de 12 Go
| Variable | Valeur | Pourquoi |
|---|---|---|
| `OLLAMA_FLASH_ATTENTION` | 1 | Moins de mémoire pour le contexte |
| `OLLAMA_KV_CACHE_TYPE` | q8_0 | Cache deux fois plus petit, presque sans perte |
| `OLLAMA_NUM_PARALLEL` | 1 | Une demande à la fois (le relais tient la file) |
| `OLLAMA_MAX_LOADED_MODELS` | 1 | Un seul modèle en mémoire |
| `OLLAMA_KEEP_ALIVE` | 30m ou plus | Ne pas recharger le modèle entre deux demandes |

`optimiser/pc-nvidia-optimiser.ps1` fait un diagnostic de la carte et d'Ollama et propose ces réglages.

## L'ancien essai
`historique/installer-atomic-chat.ps1` installait Atomic Chat, abandonné le 15/12/2026 au profit d'Ollama + Hermes. Gardé pour l'histoire.
