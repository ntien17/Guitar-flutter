import { describe, it, expect, vi } from "vitest";
import { render, screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { AuthProvider, isActiveAdmin } from "../src/auth/AuthProvider";
import { AdminApp } from "../src/App";
import { AdminApi } from "../src/lib/api";
import {
  validatePublicKey,
  type AuthPort,
  type BrowserSession,
} from "../src/lib/auth";
import type { Viewer } from "../src/types";

const identity = "11111111-1111-4111-8111-111111111111";
const session: BrowserSession = {
  access_token: "mock-test-token",
  user_id: identity,
};
const viewer: Viewer = {
  id: identity,
  email: "test@example.invalid",
  role: "admin",
  roleSource: "trusted_server",
  accountStatus: "active",
  adminEnabled: true,
};
const json = (value: unknown, status = 200) =>
  new Response(JSON.stringify(value), {
    status,
    headers: { "Content-Type": "application/json" },
  });
function port(initial: BrowserSession | null = session): AuthPort {
  let current = initial;
  const listeners = new Set<(value: BrowserSession | null) => void>();
  return {
    async getSession() {
      return current;
    },
    subscribe(listener) {
      listeners.add(listener);
      return () => listeners.delete(listener);
    },
    async signIn() {
      current = session;
      listeners.forEach((listener) => listener(current));
    },
    async signOut() {
      current = null;
      listeners.forEach((listener) => listener(null));
    },
  };
}
function transport(me = viewer) {
  return vi.fn<typeof fetch>(async (input) => {
    const url = new URL(String(input));
    if (url.pathname === "/api/v1/auth/me") return json({ data: me });
    if (url.pathname === "/api/v1/admin/dashboard")
      return json({
        data: {
          lessons: { draft: 2, published: 1, archived: 0 },
          writes_enabled: true,
        },
      });
    if (
      url.pathname === "/api/v1/admin/lessons" ||
      url.pathname === "/api/v1/admin/media"
    )
      return json({ data: [], meta: { total: 0, page: 1, page_size: 12 } });
    throw new Error("Unexpected URL; no real fetch allowed");
  });
}
function open(auth: AuthPort) {
  return render(
    <AuthProvider port={auth} base="https://api.example.test">
      <AdminApp />
    </AuthProvider>,
  );
}

describe("client boundaries", () => {
  it("rejects frontend secret keys and does not infer permission from a session", () => {
    expect(validatePublicKey("sb_secret_not_allowed")).toBe(false);
    expect(validatePublicKey("sb_publishable_test_only")).toBe(true);
    expect(isActiveAdmin({ ...viewer, role: "user" }, session)).toBe(false);
    expect(
      isActiveAdmin({ ...viewer, roleSource: "unconfigured" }, session),
    ).toBe(false);
    expect(
      isActiveAdmin({ ...viewer, accountStatus: "blocked" }, session),
    ).toBe(false);
    expect(isActiveAdmin(viewer, { ...session, user_id: "other" })).toBe(false);
  });
  it("sends Bearer header and rejects cross-origin endpoints", async () => {
    const fetcher = vi.fn<typeof fetch>(async (_url, init) => {
      expect(new Headers(init?.headers).get("Authorization")).toBe(
        "Bearer token-A",
      );
      return json({ data: [] });
    });
    const api = new AdminApi(
      "https://api.example.test",
      () => "token-A",
      fetcher,
    );
    await api.request("/api/v1/lessons");
    await expect(
      api.request("https://other.example/api/v1/lessons"),
    ).rejects.toMatchObject({
      code: "INVALID_ENDPOINT",
    });
    expect(fetcher).toHaveBeenCalledTimes(1);
  });
  it("does not return an old account response after session change", async () => {
    let token = "A";
    let finish!: (value: Response) => void;
    const api = new AdminApi(
      "https://api.example.test",
      () => token,
      async () =>
        new Promise((resolve) => {
          finish = resolve;
        }),
    );
    const pending = api.request("/api/v1/auth/me");
    token = "B";
    finish(json({ data: viewer }));
    await expect(pending).rejects.toMatchObject({ code: "SESSION_CHANGED" });
  });
});

describe("Admin session guard and screens", () => {
  it("shows Login when signed out; verifies server role after login", async () => {
    const fetcher = transport();
    vi.stubGlobal("fetch", fetcher);
    open(port(null));
    await screen.findByRole("heading", { name: "Chào mừng trở lại" });
    expect(fetcher).not.toHaveBeenCalled();
    const user = userEvent.setup();
    await user.type(screen.getByLabelText("Email"), "test@example.invalid");
    await user.type(screen.getByLabelText("Mật khẩu"), "mock-only-password");
    await user.click(screen.getByRole("button", { name: "Đăng nhập" }));
    await screen.findByRole("heading", { name: "Tổng quan nội dung" });
    expect(
      fetcher.mock.calls.some(([url]) =>
        String(url).endsWith("/api/v1/auth/me"),
      ),
    ).toBe(true);
  });
  it.each(["user", "blocked", "unconfigured"])(
    "denies %s before fetching admin data",
    async (kind) => {
      const me = {
        ...viewer,
        ...(kind === "user"
          ? { role: "user" as const }
          : kind === "blocked"
            ? { accountStatus: "blocked" }
            : { roleSource: "unconfigured" }),
      };
      const fetcher = transport(me);
      vi.stubGlobal("fetch", fetcher);
      open(port());
      await screen.findByRole("heading", {
        name: "Chưa thể truy cập quản trị",
      });
      expect(
        fetcher.mock.calls.some(([url]) =>
          String(url).includes("/api/v1/admin/"),
        ),
      ).toBe(false);
    },
  );
  it("shows empty lessons and allows a new lesson form", async () => {
    vi.stubGlobal("fetch", transport());
    window.location.hash = "#/lessons";
    open(port());
    await screen.findByRole("heading", { name: "Chưa có bài học phù hợp" });
    await userEvent
      .setup()
      .click(screen.getByRole("link", { name: "+ Bài học mới" }));
    await screen.findByRole("heading", { name: "Soạn bài học mới" });
    expect(screen.getByLabelText("Tiêu đề")).toBeInTheDocument();
  });
  it("shows server error without leaking raw messages", async () => {
    const base = transport();
    vi.stubGlobal(
      "fetch",
      vi.fn<typeof fetch>(async (input, init) =>
        String(input).includes("/admin/lessons")
          ? json(
              {
                error: {
                  code: "STAGE3_DATA_UNAVAILABLE",
                  message: "PRIVATE key detail",
                },
              },
              503,
            )
          : base(input, init),
      ),
    );
    window.location.hash = "#/lessons";
    open(port());
    await screen.findByRole("alert");
    expect(screen.queryByText(/PRIVATE/)).not.toBeInTheDocument();
    expect(screen.getByRole("button", { name: "Thử lại" })).toBeInTheDocument();
  });
  it("dashboard error stops loading and offers retry", async () => {
    const base = transport();
    vi.stubGlobal(
      "fetch",
      vi.fn<typeof fetch>(async (input, init) =>
        String(input).includes("/admin/dashboard")
          ? json({ error: { code: "STAGE3_DATA_UNAVAILABLE" } }, 503)
          : base(input, init),
      ),
    );
    open(port());
    await screen.findByText(
      "Thống kê chưa sẵn sàng. Hãy thử lại bằng nút phía trên.",
    );
    expect(screen.queryByRole("status")).not.toBeInTheDocument();
    expect(screen.getByRole("button", { name: "Thử lại" })).toBeInTheDocument();
  });
  it("read-only capability disables editor mutations", async () => {
    const base = transport();
    vi.stubGlobal(
      "fetch",
      vi.fn<typeof fetch>(async (input, init) =>
        String(input).includes("/admin/dashboard")
          ? json({
              data: {
                lessons: { draft: 0, published: 0, archived: 0 },
                writes_enabled: false,
              },
            })
          : base(input, init),
      ),
    );
    window.location.hash = "#/lessons/new";
    open(port());
    await screen.findByText(/Chế độ chỉ đọc/);
    expect(screen.getByRole("button", { name: "Lưu bản nháp" })).toBeDisabled();
    expect(
      screen.getByRole("button", { name: "Lưu & xuất bản" }),
    ).toBeDisabled();
  });
  it("saving then publishing uses REST and allowlisted lesson columns", async () => {
    const base = transport();
    const writes: { path: string; body: unknown }[] = [];
    const lessonId = "55555555-5555-4555-8555-555555555555";
    const row = {
      id: lessonId,
      title: "Lesson C",
      topic: "Chords",
      level: "basic",
      duration_minutes: 15,
      order_index: 0,
      description: "",
      content_markdown: "Practice slowly.",
      cover_media_id: null,
      status: "draft",
    };
    vi.stubGlobal(
      "fetch",
      vi.fn<typeof fetch>(async (input, init) => {
        const path = new URL(String(input)).pathname;
        if (init?.method === "POST") {
          writes.push({
            path,
            body: init.body ? JSON.parse(String(init.body)) : null,
          });
          return json(
            {
              data: {
                ...row,
                status: path.endsWith("/publish") ? "published" : "draft",
              },
            },
            200,
          );
        }
        if (path === `/api/v1/admin/lessons/${lessonId}`)
          return json({ data: row });
        return base(input, init);
      }),
    );
    window.location.hash = "#/lessons/new";
    open(port());
    const user = userEvent.setup();
    await screen.findByLabelText("Tiêu đề");
    await waitFor(() =>
      expect(
        screen.getByRole("button", { name: "Lưu & xuất bản" }),
      ).toBeEnabled(),
    );
    await user.type(screen.getByLabelText("Tiêu đề"), "Lesson C");
    await user.type(screen.getByLabelText("Chủ đề"), "Chords");
    await user.type(
      screen.getByLabelText("Nội dung hướng dẫn"),
      "Practice slowly.",
    );
    await user.click(screen.getByRole("button", { name: "Lưu & xuất bản" }));
    await user.click(await screen.findByRole("button", { name: "Xác nhận" }));
    await waitFor(() => expect(writes.length).toBe(2));
    expect(writes[0]?.path).toBe("/api/v1/admin/lessons");
    expect(writes[0]?.body).not.toHaveProperty("role");
    expect(writes[0]?.body).not.toHaveProperty("created_at");
    expect(writes[1]?.path).toBe(`/api/v1/admin/lessons/${lessonId}/publish`);
  });
});

describe("MVP Admin pages", () => {
  it("loads question library and opens a validated question editor", async () => {
    const base = transport();
    vi.stubGlobal(
      "fetch",
      vi.fn<typeof fetch>(async (input, init) => {
        if (new URL(String(input)).pathname === "/api/v1/admin/exercises")
          return json({ data: [], pagination: { total: 0 } });
        return base(input, init);
      }),
    );
    window.location.hash = "#/exercises";
    open(port());
    await screen.findByText("Chưa có câu hỏi phù hợp.");
    await userEvent.click(screen.getByRole("button", { name: "Thêm câu hỏi" }));
    expect(screen.getByLabelText("Câu hỏi")).toBeRequired();
    expect(screen.getByLabelText("Đáp án đúng")).toBeRequired();
    expect(screen.getByRole("button", { name: "Lưu câu hỏi" })).toBeEnabled();
  });
  it("lists accounts and changes only User status through the protected REST endpoint", async () => {
    const base = transport();
    const writes: unknown[] = [];
    vi.spyOn(window, "confirm").mockReturnValue(true);
    vi.stubGlobal(
      "fetch",
      vi.fn<typeof fetch>(async (input, init) => {
        const path = new URL(String(input)).pathname;
        if (path === "/api/v1/admin/users")
          return json({
            data: [
              {
                user_id: "22222222-2222-4222-8222-222222222222",
                email: "learner@example.invalid",
                role: "user",
                status: "active",
                total_count: 1,
              },
            ],
          });
        if (path.endsWith("/status")) {
          writes.push(JSON.parse(String(init?.body)));
          return json({ data: { status: "blocked" } });
        }
        return base(input, init);
      }),
    );
    window.location.hash = "#/users";
    open(port());
    await screen.findByText("learner@example.invalid");
    await userEvent.click(screen.getByRole("button", { name: "Khóa" }));
    await waitFor(() => expect(writes).toEqual([{ status: "blocked" }]));
    expect(
      screen.queryByRole("button", { name: "Cấp Admin" }),
    ).not.toBeInTheDocument();
  });
});

describe("curriculum authoring", () => {
  it("imports original content only through authenticated Admin APIs and leaves publication controlled", async () => {
    const writes: { path: string; body: unknown }[] = [];
    const base = transport();
    const row = {
      title: "Course lesson",
      topic: "foundation",
      level: "basic",
      duration_minutes: 15,
      order_index: 1,
      description: "Learn clearly",
      cover_media_id: null,
      content_markdown: "## Goal\nLearn\n## Step\nPractice",
    };
    vi.stubGlobal(
      "fetch",
      vi.fn<typeof fetch>(async (input, init) => {
        const raw = String(input);
        if (raw.endsWith("/api/v1/admin/curriculum/sample/cover"))
          return new Response(
            new Uint8Array([137, 80, 78, 71]),
            { headers: { 'Content-Type': 'image/png' } },
          );
        const path = new URL(raw).pathname;
        if (path === "/api/v1/admin/curriculum")
          return json({
            data: {
              version: 1,
              chords: [],
              lessons: [
                {
                  slug: "sample",
                  lesson: row,
                  cover: "/curriculum/strings.png",
                  questions: [
                    {
                      question_text: "Question?",
                      options: ["Yes", "No"],
                      correct_answer: "Yes",
                      explanation: "Reason",
                      type: "chord_recognition",
                      is_published: false,
                    },
                  ],
                },
              ],
            },
          });
        if (init?.method === "POST") {
          writes.push({
            path,
            body:
              init.body instanceof FormData
                ? "multipart"
                : JSON.parse(String(init?.body)),
          });
          if (path === "/api/v1/admin/media")
            return json({
              data: { id: "77777777-7777-4777-8777-777777777777" },
            });
          if (path === "/api/v1/admin/lessons")
            return json({
              data: {
                id: "55555555-5555-4555-8555-555555555555",
                ...row,
                status: "draft",
              },
            });
          return json({ data: { id: "question" } });
        }
        if (path === "/api/v1/admin/exercises") return json({ data: [] });
        return base(input, init);
      }),
    );
    window.location.hash = "#/curriculum";
    open(port());
    await screen.findByText("Course lesson");
    await userEvent.click(
      screen.getByRole("button", { name: "Nhập thành bản nháp" }),
    );
    await screen.findByRole("link", { name: "Mở bài đã tạo" });
    await waitFor(() => expect(writes.length).toBe(3));
    expect(writes.map((w) => w.path)).toEqual([
      "/api/v1/admin/media",
      "/api/v1/admin/lessons",
      "/api/v1/admin/exercises",
    ]);
    expect(writes[1]?.body).not.toHaveProperty("status");
    expect(writes[2]?.body).toHaveProperty("is_published", false);
    expect(writes[2]?.body).toHaveProperty(
      "lesson_id",
      "55555555-5555-4555-8555-555555555555",
    );
  });
  it("preserves unsaved editor state when session token refreshes for the same admin user", async () => {
    vi.stubGlobal("fetch", transport());
    let emit!: (value: BrowserSession | null) => void;
    const auth: AuthPort = {
      async getSession() {
        return session;
      },
      subscribe(listener) {
        emit = listener;
        return () => {};
      },
      async signIn() {},
      async signOut() {},
    };
    window.location.hash = "#/lessons/new";
    open(auth);
    const titleInput = (await screen.findByLabelText("Tiêu đề")) as HTMLInputElement;
    await userEvent.type(titleInput, "Draft kept across tab switch");
    expect(titleInput.value).toBe("Draft kept across tab switch");

    emit({ ...session, access_token: "refreshed-token-2" });
    await waitFor(() =>
      expect(
        (screen.getByLabelText("Tiêu đề") as HTMLInputElement).value,
      ).toBe("Draft kept across tab switch"),
    );
  });
});
