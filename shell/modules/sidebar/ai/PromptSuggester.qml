import QtQuick

// Asks Claude Code what the user might want to send next.
QtObject {
    id: root

    required property ChatState chat
    required property ClaudeAccounts accounts
    required property CliRuns cli

    property var suggestions: []
    property bool loading: false

    readonly property Component runner: Component {
        RunOnce {}
    }

    function clear(): void {
        root.suggestions = [];
    }

    function suggest(draft: string): void {
        if (!root.chat.isClaudeCode || root.loading)
            return;
        root.loading = true;
        root.clear();
        root.ask(root.prompt(draft.trim()), text => {
            root.loading = false;
            root.suggestions = root.read(text);
        });
    }

    function requestTitle(chatId: string, firstMessage: string): void {
        const prompt = "Output ONLY a concise 2-4 word title for the following message. No quotes, no trailing punctuation, no explanation.\n\nMessage: " + firstMessage.substring(0, 200);
        root.ask(prompt, text => root.chat.setTitle(chatId, text));
    }

    // One question outside any chat. An error answers with nothing.
    function ask(prompt: string, answered: var): void {
        root.runner.createObject(root, {
            command: [root.accounts.bin, "-p", prompt, "--output-format", "json"],
            workingDirectory: root.cli.workingDirectory,
            environment: root.accounts.environment,
            running: true,
            finished: out => {
                let text = "";
                try {
                    const answer = JSON.parse(out);
                    text = answer.is_error ? "" : String(answer.result || "");
                } catch (e) {
                    // Not an answer: the CLI could not run.
                }
                answered(text);
            }
        });
    }

    function prompt(draft: string): string {
        const said = root.chat.store.current().messages.filter(m => (m.isUser || m.isFinished) && (m.text || "").trim() !== "");
        const context = said.slice(-6).map(m => (m.isUser ? "User" : "Assistant") + ": " + m.text.trim()).join("\n");
        if (context === "" && draft === "")
            return "Suggest exactly 4 short, varied example prompts a user might ask a helpful AI desktop assistant. Reply with ONLY a JSON array of 4 short strings, nothing else.";
        return "You are suggesting what the user might type NEXT in this chat. Based only on the context below, propose exactly 4 short, specific follow-up prompts they are likely to want to send next. Reply with ONLY a JSON array of 4 short strings, nothing else.\n\n" + (context !== "" ? "Conversation so far:\n" + context + "\n\n" : "") + (draft !== "" ? "The user has started typing: \"" + draft + "\"\n\n" : "");
    }

    // The array the model was asked for, even with prose around it.
    function read(text: string): var {
        try {
            const list = JSON.parse((text.match(/\[[\s\S]*\]/) || ["[]"])[0]);
            return list.slice(0, 6).map(String);
        } catch (e) {
            return [];
        }
    }
}
