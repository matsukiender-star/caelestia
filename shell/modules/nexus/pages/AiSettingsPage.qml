pragma ComponentBehavior: Bound

import "./ai"
import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components.controls
import qs.services
import qs.modules.nexus.common

PageBase {
    id: root

    title: qsTr("AI Assistant")

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.large

        ApiKeys {
            id: apiKeys
        }

        OllamaSetup {
            id: ollama
        }

        ClaudeCli {
            id: claude
        }

        ClaudeAccounts {
            id: accounts

            cli: claude
        }

        SettingsSection {
            title: qsTr("Local provider")

            ToggleRow {
                last: !GlobalConfig.ai.enableOllama
                text: qsTr("Ollama")
                reset: ({ node: GlobalConfig.ai, setting: "enableOllama" })
                checked: GlobalConfig.ai.enableOllama
                onToggled: GlobalConfig.ai.enableOllama = checked
            }

            SettingsRow {
                visible: GlobalConfig.ai.enableOllama
                last: !ollama.canInstall
                label: qsTr("Status")
                readout: ollama.statusText
                subtext: ollama.hintText
            }

            NavRow {
                visible: ollama.canInstall
                icon: "download"
                label: qsTr("Download Ollama")
                status: ollama.installing ? (ollama.installStatus || qsTr("Installing…")) : ollama.installStatus
                onClicked: ollama.install()
            }
        }

        SettingsSection {
            title: qsTr("Claude")

            ToggleRow {
                text: qsTr("Claude Code")
                subtext: qsTr("Uses the Claude CLI and your Claude login")
                reset: ({ node: GlobalConfig.ai, setting: "enableClaudeCode" })
                checked: GlobalConfig.ai.enableClaudeCode
                onToggled: GlobalConfig.ai.enableClaudeCode = checked
            }

            ToggleRow {
                visible: GlobalConfig.ai.enableClaudeCode
                text: qsTr("Let the CLI run its own tools")
                subtext: qsTr("Off by default; the assistant's own tools do not need it")
                reset: ({ node: GlobalConfig.ai, setting: "claudeCodeSkipPermissions" })
                checked: GlobalConfig.ai.claudeCodeSkipPermissions
                onToggled: GlobalConfig.ai.claudeCodeSkipPermissions = checked
            }

            ToggleRow {
                text: qsTr("Claude API")
                subtext: qsTr("Pay-per-token API with an Anthropic key")
                reset: ({ node: GlobalConfig.ai, setting: "enableClaude" })
                checked: GlobalConfig.ai.enableClaude
                onToggled: GlobalConfig.ai.enableClaude = checked
            }
        }

        SettingsSection {
            title: qsTr("Other providers")

            ToggleRow {
                text: qsTr("OpenAI")
                subtext: qsTr("Pay-per-token API with an OpenAI key")
                reset: ({ node: GlobalConfig.ai, setting: "enableOpenai" })
                checked: GlobalConfig.ai.enableOpenai
                onToggled: GlobalConfig.ai.enableOpenai = checked
            }

            ToggleRow {
                text: qsTr("Gemini")
                subtext: qsTr("Google's OpenAI-compatible endpoint")
                reset: ({ node: GlobalConfig.ai, setting: "enableGemini" })
                checked: GlobalConfig.ai.enableGemini
                onToggled: GlobalConfig.ai.enableGemini = checked
            }

            ToggleRow {
                text: qsTr("OpenRouter")
                subtext: qsTr("One key for models from multiple vendors")
                reset: ({ node: GlobalConfig.ai, setting: "enableOpenrouter" })
                checked: GlobalConfig.ai.enableOpenrouter
                onToggled: GlobalConfig.ai.enableOpenrouter = checked
            }

            ToggleRow {
                text: qsTr("opencode Zen")
                subtext: qsTr("Pay per token; no subscription")
                reset: ({ node: GlobalConfig.ai, setting: "enableOpencode" })
                checked: GlobalConfig.ai.enableOpencode
                onToggled: GlobalConfig.ai.enableOpencode = checked
            }

            ToggleRow {
                text: qsTr("opencode Go")
                subtext: qsTr("Monthly subscription; shares Zen's key")
                reset: ({ node: GlobalConfig.ai, setting: "enableOpencodeGo" })
                checked: GlobalConfig.ai.enableOpencodeGo
                onToggled: GlobalConfig.ai.enableOpencodeGo = checked
            }

            ToggleRow {
                text: qsTr("Cheaper Inference")
                subtext: qsTr("OpenAI-compatible gateway; one key for models from multiple vendors")
                reset: ({ node: GlobalConfig.ai, setting: "enableCheaperInference" })
                checked: GlobalConfig.ai.enableCheaperInference
                onToggled: GlobalConfig.ai.enableCheaperInference = checked
            }

            ToggleRow {
                text: qsTr("opencode CLI")
                subtext: qsTr("Uses the opencode CLI and its login; read-only unless the chat's mode says otherwise")
                reset: ({ node: GlobalConfig.ai, setting: "enableOpencodeCli" })
                checked: GlobalConfig.ai.enableOpencodeCli
                onToggled: GlobalConfig.ai.enableOpencodeCli = checked
            }

            ToggleRow {
                text: qsTr("Antigravity CLI")
                subtext: qsTr("Uses the agy CLI and its login; read-only unless the chat's mode says otherwise")
                reset: ({ node: GlobalConfig.ai, setting: "enableAntigravityCli" })
                checked: GlobalConfig.ai.enableAntigravityCli
                onToggled: GlobalConfig.ai.enableAntigravityCli = checked
            }

            ToggleRow {
                text: qsTr("Codex CLI")
                subtext: qsTr("Uses the codex CLI, its login and its model; read-only unless the chat's mode says otherwise")
                reset: ({ node: GlobalConfig.ai, setting: "enableCodexCli" })
                checked: GlobalConfig.ai.enableCodexCli
                onToggled: GlobalConfig.ai.enableCodexCli = checked
            }
        }

        SettingsSection {
            title: qsTr("API keys")
            visible: ["enableClaude", "enableOpenai", "enableGemini", "enableOpenrouter", "enableOpencode", "enableOpencodeGo", "enableCheaperInference"].some(setting => GlobalConfig.ai[setting])

            ApiKeyField {
                visible: GlobalConfig.ai.enableClaude
                keys: apiKeys
                provider: "claude"
                envName: "ANTHROPIC_API_KEY"
            }

            ApiKeyField {
                visible: GlobalConfig.ai.enableOpenai
                keys: apiKeys
                provider: "openai"
                envName: "OPENAI_API_KEY"
            }

            ApiKeyField {
                visible: GlobalConfig.ai.enableGemini
                keys: apiKeys
                provider: "gemini"
                envName: "GEMINI_API_KEY"
            }

            ApiKeyField {
                visible: GlobalConfig.ai.enableOpenrouter
                keys: apiKeys
                provider: "openrouter"
                envName: "OPENROUTER_API_KEY"
            }

            ApiKeyField {
                visible: GlobalConfig.ai.enableOpencode || GlobalConfig.ai.enableOpencodeGo
                keys: apiKeys
                provider: "opencode"
                envName: "OPENCODE_API_KEY"
            }

            ApiKeyField {
                visible: GlobalConfig.ai.enableCheaperInference
                keys: apiKeys
                provider: "cheaperinference"
                envName: "CHEAPER_INFERENCE_API_KEY"
            }
        }

        SettingsSection {
            title: qsTr("Claude Code")
            visible: GlobalConfig.ai.enableClaudeCode

            SettingsRow {
                label: qsTr("Status")
                readout: {
                    if (!claude.installed)
                        return qsTr("Not installed");
                    if (UpdateChecker.claudeCodeHasUpdate)
                        return claude.shortVersion + " -> " + UpdateChecker.claudeCodeLatestVersion;
                    return claude.shortVersion;
                }
            }
            NavRow {
                icon: claude.installed && !UpdateChecker.claudeCodeHasUpdate ? "refresh" : "download"
                label: {
                    if (!claude.installed)
                        return qsTr("Download Claude Code");
                    if (UpdateChecker.claudeCodeHasUpdate)
                        return qsTr("Update Claude Code");
                    return qsTr("Check for updates");
                }
                status: {
                    if (claude.installing)
                        return claude.installStatus || qsTr("Installing…");
                    if (UpdateChecker.claudeCodeChecking)
                        return qsTr("Checking…");
                    if (claude.installStatus !== "")
                        return claude.installStatus;
                    if (claude.installed && !UpdateChecker.claudeCodeHasUpdate && UpdateChecker.claudeCodeLatestVersion !== "")
                        return qsTr("Up to date");
                    return "";
                }
                onClicked: claude.installOrCheck()
            }
        }

        SettingsSection {
            title: qsTr("Claude accounts")
            visible: GlobalConfig.ai.enableClaudeCode

            Repeater {
                model: accounts.accounts()

                AccountRow {
                    accounts: accounts
                }
            }
            NavRow {
                icon: "login"
                label: qsTr("Log in to selected account")
                status: claude.installed ? "" : qsTr("Install Claude Code first")
                onClicked: {
                    if (claude.installed)
                        accounts.loginActive();
                }
            }
            NavRow {
                icon: "person_add"
                label: qsTr("Add another account & log in")
                status: claude.installed ? qsTr("Log into a different Claude account") : qsTr("Install Claude Code first")
                onClicked: {
                    if (claude.installed)
                        accounts.addAndLogin();
                }
            }
        }

        SettingsSection {
            title: qsTr("Sidebar integration")

            ToggleRow {
                text: qsTr("Show News tab")
                subtext: qsTr("Show the News tab in the sidebar")
                reset: ({ node: GlobalConfig.ai, setting: "showNews" })
                checked: GlobalConfig.ai.showNews
                onToggled: GlobalConfig.ai.showNews = checked
            }

            ToggleRow {
                text: qsTr("Show Caelestia mode")
                subtext: qsTr("Show the Caelestia Mode toggle at the bottom of notifications")
                reset: ({ node: GlobalConfig.ai, setting: "showCaelestiaMode" })
                checked: GlobalConfig.ai.showCaelestiaMode
                onToggled: GlobalConfig.ai.showCaelestiaMode = checked
            }
        }

        SettingsSection {
            title: qsTr("History")

            ToggleRow {
                text: qsTr("Save chat history")
                subtext: qsTr("Keep conversations between sessions; the sidebar's clear button removes what was already saved")
                reset: ({ node: GlobalConfig.ai, setting: "saveChatHistory" })
                checked: GlobalConfig.ai.saveChatHistory
                onToggled: GlobalConfig.ai.saveChatHistory = checked
            }
        }
    }
}
