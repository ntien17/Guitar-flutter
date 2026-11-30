import type { LessonInput as LessonWrite } from "../modules/lessons/lesson.schemas.js";
export const curriculumChords = [
  {
    name: "C",
    level: "basic",
    positions: [-1, 3, 2, 0, 1, 0],
    fingers: [0, 3, 2, 0, 1, 0],
    base_fret: 1,
  },
  {
    name: "G",
    level: "basic",
    positions: [3, 2, 0, 0, 0, 3],
    fingers: [2, 1, 0, 0, 0, 3],
    base_fret: 1,
  },
  {
    name: "Am",
    level: "basic",
    positions: [-1, 0, 2, 2, 1, 0],
    fingers: [0, 0, 2, 3, 1, 0],
    base_fret: 1,
  },
  {
    name: "Em",
    level: "basic",
    positions: [0, 2, 2, 0, 0, 0],
    fingers: [0, 2, 3, 0, 0, 0],
    base_fret: 1,
  },
  {
    name: "D",
    level: "basic",
    positions: [-1, -1, 0, 2, 3, 2],
    fingers: [0, 0, 0, 1, 3, 2],
    base_fret: 1,
  },
  {
    name: "F",
    level: "intermediate",
    positions: [1, 3, 3, 2, 1, 1],
    fingers: [1, 3, 4, 2, 1, 1],
    base_fret: 1,
  },
];
export type Pattern = {
  title: string;
  positions: { string: number; fret: number; label: string; finger?: number }[];
};
const major: Pattern = {
  title: "Gam Đô trưởng – một quãng tám",
  positions: [
    { string: 5, fret: 3, label: "C", finger: 2 },
    { string: 5, fret: 5, label: "D", finger: 4 },
    { string: 4, fret: 2, label: "E", finger: 1 },
    { string: 4, fret: 3, label: "F", finger: 2 },
    { string: 4, fret: 5, label: "G", finger: 4 },
    { string: 3, fret: 2, label: "A", finger: 1 },
    { string: 3, fret: 4, label: "B", finger: 3 },
    { string: 3, fret: 5, label: "C", finger: 4 },
  ],
};
const pentatonic: Pattern = {
  title: "A minor Pentatonic – vị trí 5",
  positions: [
    { string: 6, fret: 5, label: "A", finger: 1 },
    { string: 6, fret: 8, label: "C", finger: 4 },
    { string: 5, fret: 5, label: "D", finger: 1 },
    { string: 5, fret: 7, label: "E", finger: 3 },
    { string: 4, fret: 5, label: "G", finger: 1 },
    { string: 4, fret: 7, label: "A", finger: 3 },
    { string: 3, fret: 5, label: "C", finger: 1 },
    { string: 3, fret: 7, label: "D", finger: 3 },
    { string: 2, fret: 5, label: "E", finger: 1 },
    { string: 2, fret: 8, label: "G", finger: 4 },
    { string: 1, fret: 5, label: "A", finger: 1 },
    { string: 1, fret: 8, label: "C", finger: 4 },
  ],
};
const finger: Pattern = {
  title: "Luyện ngón 1–2–3–4 tại ngăn 5",
  positions: [6, 5, 4, 3, 2, 1].flatMap((string) =>
    [5, 6, 7, 8].map((fret, i) => ({
      string,
      fret,
      finger: i + 1,
      label: ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"][
        (([0, 64, 59, 55, 50, 45, 40][string] ?? 40) + fret) % 12
      ]!,
    })),
  ),
};
export type CurriculumQuestion = {
  type: "chord_recognition" | "rhythm_recognition";
  question_text: string;
  options: string[];
  correct_answer: string;
  explanation: string;
  duration_seconds: number;
  is_published: boolean;
  from_chord: null;
  to_chord: null;
  audio_url: null;
};
export type CurriculumEntry = {
  slug: string;
  lesson: LessonWrite;
  questions: CurriculumQuestion[];
  cover: string;
};
const quiz = (
  q: string,
  options: string[],
  explanation: string,
  type: CurriculumQuestion["type"] = "chord_recognition",
): CurriculumQuestion => ({
  type,
  question_text: q,
  options,
  correct_answer: options[0]!,
  explanation,
  duration_seconds: 60,
  is_published: false,
  from_chord: null,
  to_chord: null,
  audio_url: null,
});
function make(
  slug: string,
  title: string,
  level: "basic" | "intermediate",
  topic: string,
  goals: string[],
  steps: [string, string][],
  question: CurriculumQuestion,
  chords: string[] = [],
  pattern?: Pattern,
): CurriculumEntry {
  const diagrams = chords
    .map((name) => curriculumChords.find((c) => c.name === name))
    .filter((c) => !!c)
    .map(({ level: _, ...c }) => "```chord\n" + JSON.stringify(c) + "\n```")
    .join("\n\n");
  return {
    slug,
    cover: `/curriculum/${pattern ? slug : chords.length ? "chords" : slug === "anatomy" ? "anatomy" : slug === "posture" ? "posture" : "strings"}.png`,
    lesson: {
      title,
      level,
      topic,
      duration_minutes: level === "basic" ? 15 : 20,
      order_index: 0,
      description: goals.join(" · "),
      cover_media_id: null,
      content_markdown:
        "## Mục tiêu\n" +
        goals.map((g) => "- " + g).join("\n") +
        "\n\n" +
        steps.map(([t, c], i) => `## Bước ${i + 1}: ${t}\n${c}`).join("\n\n") +
        "\n\n" +
        diagrams +
        (pattern
          ? "\n\n```fretboard\n" + JSON.stringify(pattern) + "\n```"
          : ""),
    },
    questions: [
      question,
      quiz(
        "Khi luyện bài này, điều nào nên được ưu tiên?",
        [
          "Tiếng rõ và nhịp đều ở tốc độ chậm",
          "Tăng lên tốc độ tối đa ngay",
          "Bấm thật mạnh dù tiếng đã rõ",
        ],
        "Chỉ tăng tốc khi có thể lặp lại phần tập chậm với tiếng rõ, nhịp ổn định và tư thế thả lỏng.",
      ),
    ],
  };
}
export const guitarCurriculum: CurriculumEntry[] = [
  make(
    "anatomy",
    "Cấu tạo đàn guitar",
    "basic",
    "foundation",
    ["Nhận biết bộ phận chính", "Hiểu đường đi rung động"],
    [
      [
        "Quan sát",
        "Tìm đầu đàn, khóa lên dây, lược đàn, cần, các phím, thùng đàn, lỗ thoát âm và ngựa đàn. Dây được giữ giữa khóa và ngựa; lược cố định khoảng cách dây ở đầu cần.",
      ],
      [
        "Nghe cộng hưởng",
        "Gảy một dây buông. Rung động truyền qua ngựa vào mặt đàn; thùng đàn góp phần khuếch đại tiếng đàn acoustic. Không ép cánh tay quá chặt lên mặt đàn.",
      ],
      [
        "Thực hành",
        "Chỉ vào từng bộ phận và nói tên. Khi chỉnh dây, xoay khóa rất ít và theo dõi Tuner thay vì xoay nhiều vòng khi chưa biết dây đang cao hay thấp.",
      ],
    ],
    quiz(
      "Bộ phận nào dùng để thay đổi độ căng của dây?",
      ["Khóa lên dây", "Lỗ thoát âm", "Thanh phím"],
      "Khóa cuốn hoặc nhả dây, thay đổi độ căng và cao độ.",
    ),
  ),
  make(
    "posture",
    "Tư thế ngồi và cách cầm đàn",
    "basic",
    "foundation",
    ["Giữ đàn vững mà không siết tay", "Phân biệt vai trò hai tay"],
    [
      [
        "Chuẩn bị",
        "Ngồi trên ghế vững, hai chân có điểm tựa. Người thuận tay phải có thể đặt eo đàn trên đùi phải; tư thế cổ điển thường đặt trên đùi trái và dùng giá kê phù hợp.",
      ],
      [
        "Hai tay",
        "Vai thư giãn, cổ tay bấm không gập quá mức. Ngón cái tựa phía sau cần; đầu ngón bấm đặt gần thanh phím phía thân đàn, không đè lên thanh kim loại.",
      ],
      [
        "Thực hành",
        "Gảy từng dây trong một phút. Nếu cần nhấc vai hoặc siết cần để giữ đàn, chỉnh vị trí đàn trước. Nghỉ ngắn khi tay mỏi.",
      ],
    ],
    quiz(
      "Đặt đầu ngón ở đâu thường giúp giảm tiếng rè?",
      [
        "Gần thanh phím phía thân đàn, không đè lên phím",
        "Đè chính giữa thanh kim loại",
        "Thật xa thanh phím",
      ],
      "Vị trí gần phím thường cần ít lực hơn; luôn kiểm tra từng dây.",
    ),
  ),
  make(
    "strings",
    "Tên và thứ tự sáu dây",
    "basic",
    "foundation",
    ["Nhớ E–A–D–G–B–E", "Phân biệt dây 1 và dây 6"],
    [
      [
        "Từ trầm đến cao",
        "Chuẩn lên dây phổ biến từ dây 6 đến 1 là E2–A2–D3–G3–B3–E4. Dây 6 dày nhất và trầm nhất; dây 1 mảnh nhất và cao nhất.",
      ],
      [
        "Đếm dây",
        "Số dây được đếm từ dây mảnh: 1 đến 6. Không nhầm số dây với chiều đọc sơ đồ; luôn xem chú giải của hình.",
      ],
      [
        "Thực hành",
        "Gảy dây 6 và nói E, tiếp tục A–D–G–B–E. Mở Tuner, chọn đúng dây và gảy riêng một dây, giữ những dây khác yên.",
      ],
    ],
    quiz(
      "Thứ tự chuẩn từ dây 6 đến 1 là gì?",
      ["E–A–D–G–B–E", "E–B–G–D–A–E", "C–D–E–F–G–A"],
      "Dây 6 là E trầm, dây 1 là E cao.",
    ),
  ),
  make(
    "diagrams",
    "Cách đọc sơ đồ hợp âm",
    "basic",
    "foundation",
    ["Đọc dây buông và dây không gảy", "Hiểu số ngón và ngăn phím"],
    [
      [
        "Đọc hình",
        "Trong ứng dụng, sáu đường dọc từ trái sang phải là dây 6 đến 1. Các đường ngang là phím; chấm là vị trí bấm. Số ngăn gốc cho biết đoạn cần đang hiển thị.",
      ],
      [
        "Ký hiệu",
        "× là không gảy, ○ là dây buông. Ngón trỏ là 1, giữa 2, áp út 3, út 4. Một ngón có thể chặn nhiều dây ở hợp âm barre.",
      ],
      [
        "Thử với C",
        "Bỏ dây 6, bấm dây 5 ngăn 3, dây 4 ngăn 2, dây 2 ngăn 1; dây 3 và 1 buông. Gảy riêng từng dây từ dây 5.",
      ],
    ],
    quiz(
      "Ký hiệu × nghĩa là gì?",
      ["Không gảy dây", "Dây buông", "Ngăn 10"],
      "× chỉ dây cần tránh; ○ mới là dây buông.",
    ),
    ["C"],
  ),
  ...(["C", "G", "Am", "Em", "D", "F"] as const).map((name) => {
    const info: Record<string, [string, string, string]> = {
      C: [
        "Đô trưởng",
        "C–E–G",
        "Dây 5 ngăn 3: ngón 3; dây 4 ngăn 2: ngón 2; dây 2 ngăn 1: ngón 1. Tránh dây 6.",
      ],
      G: [
        "Sol trưởng",
        "G–B–D",
        "Dây 6 ngăn 3: ngón 2; dây 5 ngăn 2: ngón 1; dây 1 ngăn 3: ngón 3. Các dây 4, 3, 2 buông.",
      ],
      Am: [
        "La thứ",
        "A–C–E",
        "Ngón 1 ở dây 2 ngăn 1, ngón 2 ở dây 4 ngăn 2, ngón 3 ở dây 3 ngăn 2. Gảy từ dây 5.",
      ],
      Em: [
        "Mi thứ",
        "E–G–B",
        "Ngón 2 ở dây 5 ngăn 2, ngón 3 ở dây 4 ngăn 2; các dây còn lại buông. Gảy cả sáu dây.",
      ],
      D: [
        "Re trưởng",
        "D–F#–A",
        "Ngón 1 ở dây 3 ngăn 2, ngón 3 ở dây 2 ngăn 3, ngón 2 ở dây 1 ngăn 2. Gảy từ dây 4.",
      ],
      F: [
        "Fa trưởng",
        "F–A–C",
        "Dạng đầy đủ: ngón 1 chặn ngăn 1; ngón 2 ở dây 3 ngăn 2; ngón 3 ở dây 5 ngăn 3; ngón 4 ở dây 4 ngăn 3. Người mới có thể tập bốn dây cao theo thế xx3211, tránh dây 5 và 6.",
      ],
    };
    const [full, notes, setup] = info[name]!;
    return make(
      "chord-" + name.toLowerCase(),
      `Hợp âm ${name} – ${full}`,
      "basic",
      "chords",
      [`Đặt thế ${name} chính xác`, "Gảy từng dây, sửa tiếng rè"],
      [
        ["Đặt ngón", setup],
        [
          "Kiểm tra âm",
          `Hợp âm ${name} gồm ${notes}. Gảy chậm từng dây được phép gảy. Nếu một dây tịt, kiểm tra ngón bên cạnh có chạm dây hay không; chỉnh vị trí trước khi tăng lực.`,
        ],
        [
          "Bài luyện cuối bài",
          `Bấm ${name} bốn phách, thả lỏng bốn phách. Lặp năm lần ở 50–60 BPM. Sau đó nhấc ngón rất ít và đặt lại cùng lúc.`,
        ],
      ],
      quiz(
        `Các nốt của hợp âm ${name} là gì?`,
        [notes, "C–D–F", "A–B–D"],
        `${full} gồm ${notes}. Hãy nghe từng dây thay vì chỉ nhìn hình.`,
      ),
      [name],
    );
  }),
  make(
    "basic-changes",
    "Chuyển hợp âm C–G–Am–Em",
    "basic",
    "transitions",
    ["Chuẩn bị ngón trước khi đổi", "Giữ nhịp qua lúc chuyển"],
    [
      [
        "Tách hai hợp âm",
        "Bắt đầu C và Am. Ngón trỏ ở dây 2 ngăn 1 và ngón giữa ở dây 4 ngăn 2 có thể giữ nguyên; chỉ di chuyển ngón còn lại.",
      ],
      [
        "Đếm và chuyển",
        "Đếm 1–2–3–4 ở 50 BPM. Gảy phách 1, chuẩn bị đổi ở cuối phách 4. Ban đầu có thể dừng để đặt đúng ngón, rồi giảm dần khoảng dừng.",
      ],
      [
        "Luyện có đồng hồ",
        "Mở Luyện chuyển hợp âm, chọn hai hợp âm và tập một phút. Khi đã đều, chọn C–G–Am–Em. Lượt chuyển hướng dẫn không phải điểm nhận diện âm thanh.",
      ],
    ],
    quiz(
      "Khi chuyển C sang Am, cách nào giúp giảm quãng di chuyển?",
      [
        "Giữ các ngón có vị trí chung",
        "Nhấc bàn tay thật xa cần",
        "Tăng BPM sau mọi lượt",
      ],
      "Giữ ngón chung khi tư thế vẫn thoải mái giúp giảm chuyển động thừa.",
    ),
    ["C", "G", "Am", "Em"],
  ),
  make(
    "rhythm-four",
    "Nhịp 4/4 và đệm xuống đơn giản",
    "basic",
    "rhythm",
    ["Đếm bốn phách đều", "Gảy xuống theo nhịp"],
    [
      [
        "Đếm 4/4",
        "Một ô nhịp 4/4 có bốn phách nốt đen. Đếm 1–2–3–4 với khoảng cách bằng nhau.",
      ],
      [
        "Gảy dây chặn",
        "Chặn nhẹ dây bằng tay bấm để tạo tiếng gõ. Dùng Metronome 60 BPM; gảy xuống một lần cho mỗi click.",
      ],
      [
        "Thực hành",
        "Giữ Em và gảy bốn phách mỗi ô, lặp bốn ô. Sau đó đổi Am mỗi hai ô. Giữ tay gảy nhẹ và không đẩy nhanh phách cuối.",
      ],
    ],
    quiz(
      "Một ô nhịp 4/4 thường đếm thế nào?",
      ["1–2–3–4", "1–2–3", "1–2–3–4–5"],
      "Bốn phách nốt đen tạo thành một ô nhịp 4/4.",
      "rhythm_recognition",
    ),
    ["Em", "Am"],
  ),
  make(
    "barre",
    "Hợp âm barre: F và dịch chuyển thế bấm",
    "intermediate",
    "barre",
    ["Chặn dây bằng ngón trỏ", "Dịch thế có kiểm soát"],
    [
      [
        "Tách phần barre",
        "Đặt ngón trỏ gần phím 1 và kiểm tra riêng dây 1, 2. Điều chỉnh cạnh ngón trỏ và ngón cái trước khi tăng lực.",
      ],
      [
        "Ghép F",
        "Ghép các ngón còn lại theo sơ đồ F. Gảy từng dây; tiếng rè ở dây nào thì xử lý dây đó, không gồng toàn bộ bàn tay.",
      ],
      [
        "Dịch thế",
        "Dịch nguyên thế F lên hai ngăn để thành G dạng E-shape. Nhận biết nốt gốc ở dây 6; hình thế giống nhau nhưng cao độ thay đổi.",
      ],
    ],
    quiz(
      "Dịch thế F barre từ ngăn 1 lên ngăn 3 được hợp âm gì?",
      ["G trưởng", "Am", "C trưởng"],
      "Nốt gốc trên dây 6 đi từ F lên G sau hai bán cung.",
    ),
    ["F", "G"],
  ),
  make(
    "substitutions",
    "Hợp âm thay thế trong đệm hát",
    "intermediate",
    "harmony",
    ["Nhận biết nốt chung", "Thử thay theo ngữ cảnh"],
    [
      [
        "So sánh C và Am",
        "C gồm C–E–G; Am gồm A–C–E. Hai hợp âm có C, E chung nhưng âm gốc và cảm giác hòa âm khác nhau.",
      ],
      [
        "Nghe trong vòng hòa âm",
        "Chơi C–G–Am–F chậm. Thử thay một C bằng Am rồi nghe ảnh hưởng lên giai điệu; không mặc định các hợp âm có nốt chung luôn thay được cho nhau.",
      ],
      [
        "Thực hành",
        "Chơi cùng câu hát với C và Am ở vị trí thử nghiệm. Ghi chú chỗ nghe phù hợp vào phiên luyện. Ưu tiên giai điệu và chức năng hòa âm.",
      ],
    ],
    quiz(
      "C và Am có những nốt chung nào?",
      ["C và E", "G và B", "D và F"],
      "C–E–G và A–C–E có chung C, E; thay thế còn tùy ngữ cảnh.",
    ),
    ["C", "Am"],
  ),
  make(
    "timed-changes",
    "Chuyển hợp âm theo nhịp",
    "intermediate",
    "transitions",
    ["Giữ chuyển động tay gảy", "Đổi vào đầu ô nhịp"],
    [
      [
        "Chuẩn bị",
        "Dùng nhịp 4/4, 60 BPM. Chọn C và G, chỉ gảy ở phách 1 để dành thời gian chuẩn bị tay bấm.",
      ],
      [
        "Tăng mật độ",
        "Khi ổn định, gảy ở phách 1 và 3 rồi cả bốn phách. Chuyển vào phách 1 của ô kế tiếp.",
      ],
      [
        "Luyện chu kỳ",
        "Chọn chu kỳ dễ trong chế độ chuyển hợp âm rồi rút ngắn. Chu kỳ giây chỉ hướng dẫn thời gian; dùng Metronome riêng để bám chính xác số phách.",
      ],
    ],
    quiz(
      "Khi thêm các lần gảy, mục tiêu chính là gì?",
      [
        "Giữ nhịp đều với tiếng hợp âm rõ",
        "Gảy to để che tiếng rè",
        "Bỏ qua phách 1",
      ],
      "Nhịp đều nối các hợp âm thành âm nhạc thay vì các động tác riêng lẻ.",
      "rhythm_recognition",
    ),
    ["C", "G"],
  ),
  make(
    "strumming",
    "Điệu đệm hát xuống và lên",
    "intermediate",
    "rhythm",
    ["Chia một phách thành hai phần", "Giữ chuyển động xuống–lên"],
    [
      [
        "Đếm móc đơn",
        "Đếm 1 và 2 và 3 và 4 và. Tay đi xuống ở số, đi lên ở chữ và, kể cả khi không chạm dây.",
      ],
      [
        "Mẫu đệm",
        "Mẫu D – D U – U D U: gảy ở 1, 2, và sau 2, và sau 3, 4, và sau 4. D là xuống, U là lên. Đầu tiên thử trên dây chặn.",
      ],
      [
        "Ghép hợp âm",
        "Chơi C–G–Am–F, mỗi hợp âm một ô nhịp ở 50 BPM. Nếu mất nhịp, trở lại gảy xuống bốn phách rồi thử lại mẫu mới.",
      ],
    ],
    quiz(
      "Trong cách chia phách cơ bản, tay thường đi lên ở đâu?",
      ["Ở chữ “và”", "Chỉ ở phách 1", "Chỉ khi đổi hợp âm"],
      "Số đi xuống và chữ “và” đi lên trong chuyển động móc đơn cơ bản.",
      "rhythm_recognition",
    ),
    ["C", "G", "Am", "F"],
  ),
  make(
    "fingerstyle",
    "Fingerstyle cơ bản: p–i–m–a",
    "intermediate",
    "fingerstyle",
    ["Phân công ngón gảy", "Tách bass và các dây cao"],
    [
      [
        "Đặt tay",
        "p là ngón cái, i trỏ, m giữa, a áp út. Trong bài này p gảy bass, i dây 3, m dây 2, a dây 1. Giữ bàn tay thư giãn.",
      ],
      [
        "Mẫu trên C",
        "Giữ C, gảy p dây 5 → i dây 3 → m dây 2 → a dây 1. Mỗi nốt một click ở 50 BPM; tránh giật cổ tay theo mỗi nốt.",
      ],
      [
        "Thực hành",
        "Lặp p–i–m–a bốn lần trên C rồi Am. Sau đó thử p–i–m–a–m–i, đếm sáu nốt đều thay vì ép vào bốn click.",
      ],
    ],
    quiz(
      "Ký hiệu p chỉ ngón nào?",
      ["Ngón cái", "Ngón út", "Ngón giữa"],
      "p là ngón cái; i, m, a lần lượt là trỏ, giữa, áp út.",
    ),
    ["C", "Am"],
  ),
  make(
    "major-scale",
    "Scale Đô trưởng: một quãng tám",
    "intermediate",
    "scale",
    ["Chơi C–D–E–F–G–A–B–C", "Phối hợp hai tay đều"],
    [
      [
        "Nhớ âm giai",
        "Đô trưởng dùng C–D–E–F–G–A–B. Khoảng cách: cung–cung–nửa cung–cung–cung–cung–nửa cung. E–F và B–C cách nhau nửa cung.",
      ],
      [
        "Đọc bảng phím",
        "Bắt đầu C trên dây 5 ngăn 3 và đi theo vị trí sáng. Gảy xuống–lên luân phiên, đầu ngón gần phím.",
      ],
      [
        "Luyện lên xuống",
        "Chơi lên rồi ngược về C, mỗi nốt một click ở 50 BPM. Nếu chuyển dây chưa rõ, tách riêng hai nốt ở chỗ chuyển để tập trước.",
      ],
    ],
    quiz(
      "Hai cặp nốt nửa cung trong Đô trưởng là gì?",
      ["E–F và B–C", "C–D và G–A", "D–E và F–G"],
      "Đô trưởng không có thăng giáng; E–F và B–C là hai cặp nửa cung.",
    ),
    [],
    major,
  ),
  make(
    "pentatonic",
    "A minor Pentatonic tại ngăn 5",
    "intermediate",
    "scale",
    ["Nhớ năm nốt A–C–D–E–G", "Chơi một vị trí phổ biến"],
    [
      [
        "Hiểu năm nốt",
        "A minor Pentatonic gồm A–C–D–E–G. Bắt đầu ở A trên dây 6 ngăn 5; đây chỉ là một trong nhiều vị trí có thể dùng.",
      ],
      [
        "Theo bảng phím",
        "Gảy từng nốt theo thứ tự. Mỗi dây hai nốt trong thế này; ngón 1 giữ ngăn 5, ngón 3 hoặc 4 lấy các nốt còn lại.",
      ],
      [
        "Tạo câu",
        "Chọn ba nốt A–C–D rồi kết về A. Nghỉ một phách giữa các câu. Tập nhịp điệu thay vì chỉ chạy nhanh toàn bộ scale.",
      ],
    ],
    quiz(
      "A minor Pentatonic gồm những nốt nào?",
      ["A–C–D–E–G", "A–B–C–D–F", "C–D–E–F–G"],
      "Năm nốt là bậc 1, b3, 4, 5, b7 so với A trưởng.",
    ),
    [],
    pentatonic,
  ),
  make(
    "solo",
    "Solo lead: câu nhạc và alternate picking",
    "intermediate",
    "lead",
    ["Gảy xuống–lên luân phiên", "Tạo câu có điểm nghỉ"],
    [
      [
        "Tập hai nốt",
        "Chọn A ở dây 6 ngăn 5 và C ở ngăn 8. Gảy xuống–lên đều ở 50 BPM, chỉ nhấc ngón vừa đủ.",
      ],
      [
        "Tạo câu",
        "Chơi A–C–D–C rồi nghỉ. Nghe điểm kết câu; thử kết về A để có cảm giác về chủ âm.",
      ],
      [
        "Thêm kỹ thuật",
        "Luyện riêng hammer-on nhẹ giữa hai nốt cùng dây rồi trở lại gảy từng nốt. Giữ độ lớn gần đều; không thêm kỹ thuật khi vẫn mất nhịp.",
      ],
    ],
    quiz(
      "Alternate picking cơ bản là gì?",
      [
        "Gảy xuống–lên luân phiên",
        "Chỉ gảy xuống",
        "Luôn gảy hai dây cùng lúc",
      ],
      "Đổi hướng gảy đều giúp điều phối tốc độ và giảm chuyển động thừa.",
    ),
    [],
    pentatonic,
  ),
  make(
    "finger-exercise",
    "Luyện ngón 1–2–3–4",
    "intermediate",
    "finger_exercise",
    ["Điều khiển từng ngón", "Giữ tiếng rõ khi chuyển dây"],
    [
      [
        "Đặt vị trí",
        "Tại ngăn 5: ngón 1 ngăn 5, ngón 2 ngăn 6, ngón 3 ngăn 7, ngón 4 ngăn 8. Không cần kéo rộng ở các ngăn đầu khi mới tập.",
      ],
      [
        "Chuyển dây",
        "Chơi bốn nốt từ dây 6 đến dây 1 theo bảng phím. Gảy xuống–lên luân phiên; kiểm tra ngón út không làm cả cổ tay gồng lên.",
      ],
      [
        "Luyện đều",
        "Mỗi nốt một click ở 50 BPM. Đi hết dãy, nghỉ ngắn rồi chơi ngược. Ưu tiên kiểm soát và tiếng đều, không tăng lực bấm.",
      ],
    ],
    quiz(
      "Mục tiêu đầu tiên của bài 1–2–3–4 là gì?",
      [
        "Kiểm soát từng ngón và tiếng đều",
        "Đạt tốc độ tối đa ngay",
        "Siết cần đàn liên tục",
      ],
      "Bài luyện giúp phối hợp hai tay; tốc độ đến sau.",
    ),
    [],
    finger,
  ),
].map((entry, index) => ({
  ...entry,
  lesson: { ...entry.lesson, order_index: index + 1 },
  questions: entry.questions.map((q, n) => {
    const shift = (index + n) % q.options.length;
    return {
      ...q,
      options: [...q.options.slice(shift), ...q.options.slice(0, shift)],
    };
  }),
}));
