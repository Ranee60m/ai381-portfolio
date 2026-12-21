from llm import choose_model


def test_cpu_selection_does_not_require_gpu_detection(monkeypatch):
    monkeypatch.setattr(choose_model, "nvidia_gpu", lambda: ("GPU", 8))
    assert choose_model.choose(force_cpu=True)["model"] == "qwen2.5:3b"
    assert choose_model.choose()["mode"] == "gpu"


def test_apple_silicon_uses_local_gateway(monkeypatch):
    monkeypatch.setattr(choose_model, "nvidia_gpu", lambda: None)
    monkeypatch.setattr(choose_model.platform, "system", lambda: "Darwin")
    monkeypatch.setattr(choose_model.platform, "machine", lambda: "arm64")
    monkeypatch.setattr(choose_model, "ram_gb", lambda: 16)
    selection = choose_model.choose()
    assert selection["mode"] == "mac"
    assert selection["upstream"] == "http://127.0.0.1:11434"
    assert "python -m llm.gateway" in choose_model.commands(selection)[-1]
