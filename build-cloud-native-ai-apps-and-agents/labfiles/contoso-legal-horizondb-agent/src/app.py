"""Exercise 6, Task 2: the CaseCounsel web app (Gradio).

Chat on the left; on the right, the tools the agent called (with timings) and the
memories that Mem0 retrieved from and saved to HorizonDB for each turn.

  python app.py          then open http://localhost:7860
  Ctrl+C in the terminal stops the app.
"""
import asyncio
import html
import time
from functools import wraps

import gradio as gr

from counsel_agent import build_agent
from lab_config import DB_CONFIG
from research_tools import ALL_TOOLS

UI_USER_ID = "contoso-web-session"

TOOL_LABELS = {
    "keyword_case_search": ("1", "Keyword search", "BM25 - pg_textsearch"),
    "semantic_case_search": ("2", "Semantic search", "DiskANN with filtering"),
    "precedent_graph_search": ("3", "Precedent graph", "Apache AGE"),
    "case_analyst_extract": ("4", "Case analyst", "azure_ai.extract"),
    "get_weather_evidence": ("5", "Weather evidence", "Open-Meteo API"),
}

SAMPLE_PROMPTS = [
    "Hi, I'm Priya, an attorney at Contoso Legal. My client owns a house in the Queen Anne "
    "neighborhood of Seattle, Washington. Please remember that. No legal question yet.",
    "After a heavy storm in April and May 2024, my client's yard floods every time it rains. "
    "The city repaved the road right before the storm. Does my client have a claim?",
    "Given what you found, what evidence should I start collecting?",
    "What other defendants should I consider?",
]

# ---------------------------------------------------------------- tool trace
# Each tool's invoke() is wrapped so the UI can show which tools ran and how long they took.
TRACE: list[dict] = []


def _instrument(tool_obj) -> None:
    if getattr(tool_obj, "_trace_wrapped", False):
        return
    original = tool_obj.invoke

    @wraps(original)
    async def traced_invoke(*args, **kwargs):
        entry = {"key": tool_obj.name, "start": time.perf_counter(), "end": None, "status": "running"}
        TRACE.append(entry)
        try:
            result = await original(*args, **kwargs)
            entry["status"] = "done"
            return result
        except BaseException:
            entry["status"] = "error"
            raise
        finally:
            entry["end"] = time.perf_counter()

    tool_obj.invoke = traced_invoke
    tool_obj._trace_wrapped = True


for _tool in ALL_TOOLS:
    _instrument(_tool)


def trace_html(running: bool, t0: float, total: float | None = None) -> str:
    if not TRACE and not running:
        return "<b>Tool trace</b><p style='color:#687087'>Ask a question to see the research steps.</p>"
    rows = ["<b>Tool trace</b>"]
    now = time.perf_counter()
    for entry in TRACE:
        idx, label, tech = TOOL_LABELS.get(entry["key"], ("?", entry["key"], ""))
        took = (entry["end"] or now) - entry["start"]
        icon = {"running": "&#9711;", "done": "&#10004;", "error": "&#10008;"}[entry["status"]]
        rows.append(
            f"<div style='border:1px solid #dfe3f0;border-radius:10px;padding:8px 10px;margin:6px 0'>"
            f"<b>{idx}. {label}</b> <span style='color:#687087'>({tech})</span>"
            f"<span style='float:right'>{took:.1f}s {icon}</span></div>"
        )
    if running:
        rows.append(f"<p style='color:#5b5ef7'>Running... {now - t0:.1f}s</p>")
    else:
        rows.append(f"<p style='color:#217346'><b>Completed in {total or 0:.1f} seconds</b></p>")
    return "".join(rows)


def memory_html(retrieved: list[str], saved: list[str] | None) -> str:
    def items(values, colour):
        if not values:
            return "<p style='color:#687087'>(none)</p>"
        return "".join(
            f"<div style='background:{colour};border-radius:8px;padding:6px 8px;margin:4px 0'>"
            f"{html.escape(v)}</div>" for v in values
        )
    out = f"<b>Mem0 long-term memory</b> <span style='color:#687087'>(user {UI_USER_ID})</span>"
    out += "<p><b>Retrieved for this turn</b></p>" + items(retrieved, "#eef0ff")
    if saved is None:
        out += "<p style='color:#687087'>Saving new memories after the answer...</p>"
    else:
        out += "<p><b>Saved from this turn</b></p>" + items(saved, "#edf8f0")
    return out


# ---------------------------------------------------------------- app
def build_app(memory):
    from memory_store import format_memories, save_turn, search_memories

    async def chat(message: str, history: list):
        if not message or not message.strip():
            yield history, trace_html(False, 0), memory_html([], []), ""
            return
        retrieved = search_memories(memory, message, UI_USER_ID) if memory else []
        agent = build_agent(tool_count=5, memory_block=format_memories(retrieved))

        TRACE.clear()
        t0 = time.perf_counter()
        pending = history + [{"role": "user", "content": message}]
        yield pending, trace_html(True, t0), memory_html(retrieved, None), ""

        task = asyncio.create_task(agent.run(message))
        while not task.done():
            await asyncio.sleep(0.3)
            yield pending, trace_html(True, t0), memory_html(retrieved, None), ""
        total = time.perf_counter() - t0
        try:
            answer = task.result().text
        except Exception as exc:
            answer = f"An error occurred: {exc}"

        saved: list[str] = []
        if memory and not answer.startswith("An error occurred"):
            try:
                saved = save_turn(memory, message, answer, UI_USER_ID)
            except Exception as exc:
                print(f"Mem0: couldn't save this turn ({exc}).")
        final = pending + [{"role": "assistant", "content": answer}]
        yield final, trace_html(False, t0, total), memory_html(retrieved, saved), ""

    with gr.Blocks(title="CaseCounsel - Contoso Legal", theme=gr.themes.Soft(primary_hue="indigo")) as demo:
        gr.Markdown(
            "## CaseCounsel - Contoso Legal research assistant\n"
            "Ask a Washington case-law question. CaseCounsel searches Azure HorizonDB with BM25, "
            "DiskANN vectors and a citation graph, then extracts holdings in the database."
        )
        with gr.Row():
            with gr.Column(scale=3):
                chatbot = gr.Chatbot(height=520, type="messages", show_label=False)
            with gr.Column(scale=2):
                trace_panel = gr.HTML(trace_html(False, 0))
                memory_panel = gr.HTML(memory_html([], []))
        with gr.Row():
            gr.Markdown("**Sample questions:**")
            buttons = [gr.Button(f"Sample {i + 1}", size="sm") for i in range(len(SAMPLE_PROMPTS))]
        with gr.Row():
            box = gr.Textbox(placeholder="Ask a legal question...", show_label=False, scale=5, container=False)
            send = gr.Button("Send", variant="primary", scale=1)
        gr.Markdown(
            f"<span style='color:#687087'>Connected to Azure HorizonDB: {DB_CONFIG['host']} "
            f"| database {DB_CONFIG['dbname']} | user {DB_CONFIG['user']}</span>"
        )

        send.click(chat, [box, chatbot], [chatbot, trace_panel, memory_panel, box])
        box.submit(chat, [box, chatbot], [chatbot, trace_panel, memory_panel, box])
        for button, prompt in zip(buttons, SAMPLE_PROMPTS):
            button.click(lambda p=prompt: p, outputs=box)
    return demo


if __name__ == "__main__":
    from memory_store import create_memory

    mem = create_memory()
    try:
        mem.delete_all(user_id=UI_USER_ID)  # start every app session with a clean slate
        print(f"Mem0: cleared earlier memories for {UI_USER_ID}.")
    except Exception as exc:
        print(f"Mem0: nothing to clear ({exc}).")
    build_app(mem).launch(server_name="127.0.0.1", server_port=7860)
