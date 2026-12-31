.pragma library

// What sets each AI provider apart, in one table: the name it goes by, the
// config fields it uses and the protocol it speaks. Anything that would ask
// "which provider is this" asks here instead.
//
//   enable    config field that turns it on
//   api       "ollama", "anthropic", "openai" or "cli"
//   model     config field holding the chosen model
//   url       config field holding the base address, with its default
//   env       environment variable that may carry the key
//   key       config field older versions kept the key in
//   account   provider whose stored key this one shares

var table = {
    "ollama": {
        name: "Ollama", enable: "enableOllama", api: "ollama", model: "defaultOllamaModel",
        url: "ollamaUrl", defaultUrl: "http://localhost:11434"
    },
    "claude-code": { name: "Claude Code", enable: "enableClaudeCode", api: "cli", model: "defaultClaudeCodeModel" },
    "claude": {
        name: "Claude API", enable: "enableClaude", api: "anthropic", model: "defaultClaudeModel",
        url: "anthropicUrl", defaultUrl: "https://api.anthropic.com",
        env: "ANTHROPIC_API_KEY", key: "anthropicApiKey"
    },
    "openai": {
        name: "ChatGPT", enable: "enableOpenai", api: "openai", model: "defaultOpenaiModel",
        url: "openaiUrl", defaultUrl: "https://api.openai.com/v1",
        env: "OPENAI_API_KEY", key: "openaiApiKey"
    },
    "gemini": {
        name: "Gemini", enable: "enableGemini", api: "openai", model: "defaultGeminiModel",
        url: "geminiUrl", defaultUrl: "https://generativelanguage.googleapis.com/v1beta/openai",
        env: "GEMINI_API_KEY", key: "geminiApiKey"
    },
    "openrouter": {
        name: "OpenRouter", enable: "enableOpenrouter", api: "openai", model: "defaultOpenrouterModel",
        url: "openrouterUrl", defaultUrl: "https://openrouter.ai/api/v1",
        env: "OPENROUTER_API_KEY", key: "openrouterApiKey", publicCatalogue: true
    },
    // The two opencode catalogues mix protocols: these prefixes say which models
    // speak Anthropic's, and which speak one this assistant does not.
    "opencode": {
        name: "opencode Zen", enable: "enableOpencode", api: "openai", model: "defaultOpencodeModel",
        url: "opencodeUrl", defaultUrl: "https://opencode.ai/zen/v1",
        env: "OPENCODE_API_KEY", key: "opencodeApiKey", publicCatalogue: true, sessionHeader: "x-opencode-session",
        anthropicModels: ["claude-", "qwen"], unsupportedModels: ["gpt-", "gemini-"]
    },
    "opencode-go": {
        name: "opencode Go", enable: "enableOpencodeGo", api: "openai", model: "defaultOpencodeGoModel",
        url: "opencodeGoUrl", defaultUrl: "https://opencode.ai/zen/go/v1",
        env: "OPENCODE_API_KEY", account: "opencode", publicCatalogue: true, sessionHeader: "x-opencode-session",
        anthropicModels: ["minimax-", "qwen"], unsupportedModels: []
    },
    "cheaperinference": {
        name: "Cheaper Inference", enable: "enableCheaperInference", api: "openai", model: "defaultCheaperInferenceModel",
        url: "cheaperInferenceUrl", defaultUrl: "https://api.cheaperinference.com/v1",
        env: "CHEAPER_INFERENCE_API_KEY", key: "cheaperInferenceApiKey"
    },
    "opencode-cli": { name: "opencode CLI", enable: "enableOpencodeCli", api: "cli" },
    "antigravity-cli": { name: "Antigravity CLI", enable: "enableAntigravityCli", api: "cli" },
    "codex-cli": { name: "Codex CLI", enable: "enableCodexCli", api: "cli" }
};

var ids = Object.keys(table);

function get(provider) {
    return table[provider] || table["ollama"];
}

// The providers turned on in this config, never an empty list.
function enabled(config) {
    var on = ids.filter(function (id) { return config[table[id].enable]; });
    return on.length > 0 ? on : ["ollama"];
}

function needsKey(provider) {
    return get(provider).env !== undefined;
}

// Two providers of one vendor use the key stored for the first.
function keyOwner(provider) {
    return get(provider).account || provider;
}

function keyFields() {
    return ids.filter(function (id) { return table[id].key; }).map(function (id) {
        return { provider: id, field: table[id].key };
    });
}

function baseUrl(provider, config) {
    var p = get(provider);
    return config[p.url] || p.defaultUrl;
}

function startsWithAny(text, prefixes) {
    return (prefixes || []).some(function (prefix) { return (text || "").indexOf(prefix) === 0; });
}

function supportsModel(provider, model) {
    return !startsWithAny(model, get(provider).unsupportedModels);
}

// The protocol a request for this model has to use.
function wire(provider, model) {
    var p = get(provider);
    return startsWithAny(model, p.anthropicModels) ? "anthropic" : p.api;
}

// Address and headers of a request. `path` is "chat", "models" or "generate".
function endpoint(provider, config, key, model, path, chatId) {
    var p = get(provider);
    var base = baseUrl(provider, config);
    var headers = { "Content-Type": "application/json" };

    if (p.api === "ollama")
        return { url: base + { chat: "/api/chat", models: "/api/tags", generate: "/api/generate" }[path], headers: headers };

    if (p.api === "anthropic") {
        headers["x-api-key"] = key;
        headers["anthropic-version"] = "2023-06-01";
        headers["anthropic-dangerous-direct-browser-access"] = "true";
        return { url: base + (path === "models" ? "/v1/models?limit=100" : "/v1/messages"), headers: headers };
    }

    if (key)
        headers["Authorization"] = "Bearer " + key;
    if (path === "models")
        return { url: base + "/models", headers: headers };

    var anthropic = wire(provider, model) === "anthropic";
    if (anthropic)
        headers["anthropic-version"] = "2023-06-01";
    if (p.sessionHeader && chatId)
        headers[p.sessionHeader] = chatId;
    if (provider === "openrouter") {
        headers["HTTP-Referer"] = "https://github.com/caelestia-kde/caelestia";
        headers["X-Title"] = "Caelestia Shell";
    }
    return { url: base + (anthropic ? "/messages" : "/chat/completions"), headers: headers };
}

// The chat models in a provider's answer to a "models" request.
function modelsFrom(provider, json) {
    var api = get(provider).api;
    if (api === "ollama")
        return (json.models || []).map(function (m) { return m.name; });

    var models = (json.data || []).map(function (m) { return m.id; }).filter(Boolean);
    if (api === "anthropic")
        return models.reverse();

    return models.map(function (id) { return id.replace(/^models\//, ""); }).filter(function (id) {
        return !/embed|whisper|tts|audio|image|vision-preview|moderation|rerank|dall-e/i.test(id) && supportsModel(provider, id);
    }).sort();
}
