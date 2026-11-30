import { useState } from "react";
import type { LessonWrite } from "../types";
import { ContentBlocksPreview } from './LessonContentEditor';
import { type Barre } from '../../../shared/music.mjs';
import { HorizontalFretboard } from './HorizontalFretboard';
type Diagram = {
  name: string;
  positions: number[];
  fingers: number[];
  base_fret: number;
  barres?: Barre[];
};
export function DiagramPreview({ diagram }: { diagram: Diagram }) {
  const [flipped,setFlipped]=useState(false);
  return <div className="compact-chord-preview"><strong>{diagram.name}</strong><HorizontalFretboard diagram={diagram} flipped={flipped}/><button type="button" onClick={()=>setFlipped(v=>!v)}>Lật hướng</button></div>;
}
export function LessonPreview({ lesson }: { lesson: LessonWrite }) {
  const diagrams: Diagram[] = [],
    patterns: {
      title: string;
      positions: { string: number; fret: number; label: string }[];
    }[] = [];
  let invalid = false;
  const content = lesson.content_markdown.replace(
    /^```(chord|fretboard)\s*\r?\n([\s\S]*?)^```\s*$/gm,
    (_block, kind: string, raw: string) => {
      try {
        const data = JSON.parse(raw);
        if (
          kind === "chord" &&
          Array.isArray(data.positions) &&
          data.positions.length === 6
        )
          diagrams.push(data);
        else if (kind === "fretboard" && Array.isArray(data.positions))
          patterns.push(data);
      } catch {
        invalid = true;
      }
      return "";
    },
  );
  return (
    <section className="panel lesson-preview" aria-label="Xem trước bài học">
      <span className="badge">
        {lesson.level} · {lesson.duration_minutes} phút
      </span>
      <h2>{lesson.title || "Chưa có tiêu đề"}</h2>
      <p>{lesson.description}</p>
      {lesson.content && <ContentBlocksPreview content={lesson.content} />}
      {invalid && (
        <p role="alert">Sơ đồ JSON chưa hợp lệ; cần sửa trước khi lưu.</p>
      )}
      {!lesson.content && <><div className="lesson-prose">
        {content
          .split("\n")
          .map((line, i) =>
            line.startsWith("## ") ? (
              <h3 key={i}>{line.slice(3)}</h3>
            ) : (
              <p key={i}>{line.replaceAll("**", "")}</p>
            ),
          )}
      </div>
      <div className="diagram-grid">
        {diagrams.map((d, i) => (
          <DiagramPreview key={i} diagram={d} />
        ))}
      </div>
      {patterns.map((p, i) => (
        <section key={i}>
          <h3>{p.title}</h3>
          <p>
            {p.positions
              .map((n) => `${n.label} / ${n.string}:${n.fret}`)
              .join(" → ")}
          </p>
        </section>
      ))}
      </>}
    </section>
  );
}
export function LessonContentTools({
  value,
  onChange,
}: {
  value: string;
  onChange(value: string): void;
}) {
  const [title, setTitle] = useState(""),
    [body, setBody] = useState(""),
    [name, setName] = useState(""),
    [positions, setPositions] = useState(""),
    [fingers, setFingers] = useState(""),
    [base, setBase] = useState(1),
    [error, setError] = useState("");
  function addDiagram() {
    const p = positions
      .trim()
      .split(/[\s,]+/)
      .map((v) => (v.toLowerCase() === "x" ? -1 : Number(v)));
    const f = fingers
      .trim()
      .split(/[\s,]+/)
      .map(Number);
    if (
      !name.trim() ||
      p.length !== 6 ||
      f.length !== 6 ||
      p.some((n) => !Number.isInteger(n) || n < -1 || n > 24) ||
      f.some((n) => !Number.isInteger(n) || n < 0 || n > 4)
    ) {
      setError(
        "Cần tên và 6 vị trí / 6 số ngón hợp lệ, theo thứ tự dây 6 đến 1.",
      );
      return;
    }
    onChange(
      value +
        "\n\n```chord\n" +
        JSON.stringify(
          { name: name.trim(), positions: p, fingers: f, base_fret: base },
          null,
          2,
        ) +
        "\n```",
    );
    setError("");
    setName("");
    setPositions("");
    setFingers("");
  }
  return (
    <details className="panel content-tools">
      <summary>Soạn bước học và sơ đồ hợp âm</summary>
      <label>
        Tiêu đề bước
        <input
          value={title}
          onChange={(e) => setTitle(e.target.value)}
          maxLength={150}
        />
      </label>
      <label>
        Hướng dẫn bước
        <textarea
          value={body}
          onChange={(e) => setBody(e.target.value)}
          rows={4}
        />
      </label>
      <button
        type="button"
        disabled={!title.trim() || !body.trim()}
        onClick={() => {
          onChange(`${value}\n\n## ${title.trim()}\n${body.trim()}`);
          setTitle("");
          setBody("");
        }}
      >
        Thêm bước hướng dẫn
      </button>
      <hr />
      <p>
        Mục tiêu: thêm mục <code>## Mục tiêu</code> trong nội dung, mỗi mục tiêu
        một dòng bắt đầu bằng dấu -.
      </p>
      <label>
        Tên hợp âm
        <input
          value={name}
          onChange={(e) => setName(e.target.value)}
          maxLength={30}
        />
      </label>
      <label>
        Vị trí dây 6 → 1 (x = không gảy, 0 = buông)
        <input
          value={positions}
          onChange={(e) => setPositions(e.target.value)}
          placeholder="Ví dụ: x 3 2 0 1 0"
        />
      </label>
      <label>
        Ngón tay của 6 dây (0–4)
        <input
          value={fingers}
          onChange={(e) => setFingers(e.target.value)}
          placeholder="Ví dụ: 0 3 2 0 1 0"
        />
      </label>
      <label>
        Ngăn gốc
        <input
          type="number"
          min={1}
          max={20}
          value={base}
          onChange={(e) => setBase(Number(e.target.value))}
        />
      </label>
      {error && <p role="alert">{error}</p>}
      <button type="button" onClick={addDiagram}>
        Thêm sơ đồ
      </button>
    </details>
  );
}
