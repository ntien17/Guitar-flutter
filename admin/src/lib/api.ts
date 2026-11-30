import { imageLimit, imageLimitLabel } from './media-limits';

export class ApiError extends Error {
  constructor(
    readonly code: string,
    readonly status = 0,
    readonly fields: { path: string; code: string }[] = [],
    readonly requestId?: string,
  ) {
    super(code);
  }
}
export function errorMessage(error: unknown): string {
  if (error instanceof ApiError) {
    const messages: Record<string, string> = {
      LIBRARY_SCHEMA_UNAVAILABLE: 'Thư viện Stage 7 đang chờ phê duyệt schema Development. Nội dung đang soạn được giữ lại.',
      CHORD_DEFAULT_MANAGED: 'Thế bấm mặc định đã được quản lý bằng voicing. Tải lại hợp âm và sửa voicing mặc định.',
      INVALID_VOICING: 'Thế bấm/ngón/barre không đúng hợp âm hoặc bản phối.',
      SONG_CONTENT_INVALID: 'Có ký hiệu hợp âm chưa nhận diện trong bài hát.',
      SONG_RIGHTS_REQUIRED: 'Cần xác nhận quyền sử dụng nội dung trước khi xuất bản.',
      SONG_IMPORT_INVALID: 'Chỉ import UTF-8 .txt/.cho/.chordpro tối đa 200 KB và 100.000 ký tự.',
      SONG_NOT_FOUND: 'Bài hát chưa xuất bản hoặc không còn khả dụng.',
      ACCOUNT_BLOCKED: "Tài khoản đã bị khóa.",
      FORBIDDEN: "Tài khoản không có quyền quản trị.",
      ROLE_SOURCE_UNAVAILABLE: "Nguồn quyền quản trị chưa được cấu hình.",
      ACCESS_SOURCE_UNAVAILABLE: "Dịch vụ phân quyền chưa sẵn sàng.",
      ACCESS_NOT_READY: "Tài khoản chưa được cấp quyền trong hệ thống.",
      SESSION_CHANGED: "Phiên đăng nhập đã thay đổi. Hãy thử lại.",
      STAGE3_DISABLED: "Chức năng đang chờ phê duyệt Development.",
      STAGE3_WRITES_DISABLED:
        "Chức năng ghi đang tắt, chờ phê duyệt schema và quyền.",
      STAGE3_SCHEMA_UNAVAILABLE: "Schema bài học chưa sẵn sàng.",
      MVP_SCHEMA_UNAVAILABLE:
        "Chức năng đang chờ phê duyệt schema MVP trên Development.",
      LESSON_CONTENT_INVALID:
        "Nội dung bài học chưa hợp lệ. Kiểm tra block, hợp âm và đáp án trắc nghiệm.",
      LESSON_CONTENT_SCHEMA_UNAVAILABLE: "Nội dung block đang chờ phê duyệt migration Development. Bài học Markdown cũ vẫn dùng được.",
      LESSON_CONTENT_EDITOR_REQUIRED: "Bài học đang dùng block. Hãy tải lại và sửa bằng Content Editor.",
      CHORD_NOT_FOUND:
        "Một hợp âm đã chọn không còn trong thư viện. Hãy tải lại danh sách.",
      CHORD_EXISTS: "Hợp âm đã tồn tại. Nội dung cũ được giữ nguyên.",
      VOICING_IN_USE: "Thế bấm đang được nội dung khác sử dụng, chưa thể xóa.",
      DEFAULT_VOICING_IN_USE: "Hãy chọn thế bấm mặc định khác trước khi xóa thế bấm này.",
      VOICING_NOT_FOUND: "Thế bấm không còn tồn tại. Hãy tải lại hợp âm.",
      CHORD_REVIEW_SCHEMA_REQUIRED: "Hàng chờ đang dùng manifest. Cần phê duyệt riêng schema Stage 7.5 để lưu duyệt/xuất bản.",
      CHORD_REVIEW_REQUIRED: "Hãy mở Duyệt thế bấm để sửa/xuất bản bản đã duyệt hoặc thay đổi sơ đồ mặc định.",
      HUMAN_REVIEW_REQUIRED: "Hãy xác nhận và ghi rõ kiểm tra khả năng bấm/ngón tay thực tế trước khi duyệt.",
      INVALID_REVIEW_TRANSITION: "Trạng thái duyệt không cho phép thao tác này. Hãy tải lại ứng viên.",
      REVIEW_VERSION_CONFLICT: "Ứng viên đã được thay đổi ở phiên khác. Bản sửa của bạn được giữ; tải lại trước khi gửi lại.",
      REVIEW_SOURCE_DRIFT: "Manifest nguồn khác bản đã lưu. Cần đối chiếu trước khi duyệt tiếp.",
      VOICING_EXISTS: "Đã có thế bấm giống hệt. Không tạo thêm bản trùng.",
      ADMIN_PROTECTED:
        "Chỉ được thay đổi trạng thái User; không thể khóa Admin hoặc chính mình.",
      EXERCISE_NOT_READY:
        "Câu hỏi cần có các lựa chọn khác nhau và đáp án đúng tương ứng.",
      IMAGE_TOO_LARGE: `Ảnh không được vượt quá ${imageLimitLabel}.`,
      INVALID_IMAGE: "Hãy chọn ảnh JPEG, PNG hoặc WebP hợp lệ.",
      UNSUPPORTED_IMAGE_TYPE: "Định dạng không hỗ trợ. Chỉ nhận JPEG, PNG hoặc WebP.",
      MEDIA_NOT_FOUND: "Không tìm thấy ảnh hoặc ảnh không được phép hiển thị.",
      MEDIA_ACCESS_DENIED: "Chưa có quyền đọc/ghi ảnh private. Cần kiểm tra quyền Storage.",
      MEDIA_UNAVAILABLE: "Dịch vụ ảnh chưa sẵn sàng. Hãy thử tải lại ảnh.",
      MEDIA_UPLOAD_FAILED: "Không upload được ảnh. Hãy kiểm tra kết nối và cấu hình Storage.",
      MEDIA_IN_USE: "Ảnh đang được bài học sử dụng, chưa thể xóa.",
      MEDIA_BUCKET_UNAVAILABLE: "Bucket ảnh private chưa được cấu hình đúng.",
      MEDIA_BUCKET_NOT_FOUND: "Chưa có bucket private lesson-images trên Development. Cần tạo bucket trước khi upload ảnh.",
      MEDIA_METADATA_FAILED:
        "Không lưu được metadata; ảnh vừa upload đã được thu hồi.",
      MEDIA_RECONCILE_REQUIRED:
        "Upload cần được đối soát trên máy chủ. Không tự xóa ảnh khi trạng thái chưa rõ.",
      MEDIA_CLEANUP_REQUIRED:
        "Đã bỏ tham chiếu ảnh; cần kiểm tra việc dọn file private trên máy chủ.",
      DATA_CONFLICT: "Dữ liệu vừa thay đổi. Hãy tải lại và thử lại.",
      LESSON_ARCHIVED: "Hãy lưu bài dưới dạng nháp trước khi xuất bản lại.",
      INVALID_LESSON_TRANSITION: "Trạng thái bài học đã thay đổi. Chỉ bài lưu trữ mới có thể khôi phục.",
      LESSON_INCOMPLETE: "Bài học cần tiêu đề và các bước hướng dẫn trước khi xuất bản.",
      VALIDATION_ERROR: "Thông tin chưa hợp lệ. Hãy kiểm tra các trường nhập.",
      LESSON_NOT_FOUND: "Không tìm thấy bài học.",
    };
    if (messages[error.code]) return messages[error.code]!;
    if (error.status === 401)
      return "Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.";
    if (error.status === 403) return "Không đủ quyền hoặc tài khoản đã bị chặn.";
    if (error.status === 409) return "Dữ liệu hoặc trạng thái đã thay đổi. Hãy tải lại trước khi thử lại.";
    if (error.status === 503) return "Backend hoặc chức năng đang chưa sẵn sàng. Hãy thử lại sau.";
  }
  return "Không thể hoàn tất yêu cầu. Hãy kiểm tra kết nối và thử lại.";
}
export function validateApiBase(
  baseUrl: string,
  allowHttp = import.meta.env.DEV || import.meta.env.MODE === 'development',
): URL {
  const base = new URL(baseUrl);
  if (
    !["https:", ...(allowHttp ? ["http:"] : [])].includes(base.protocol) ||
    base.username ||
    base.password ||
    base.search ||
    base.hash ||
    base.pathname !== "/"
  )
    throw new Error("Invalid API configuration");
  return base;
}
export class AdminApi {
  private readonly base: URL;
  constructor(
    baseUrl: string,
    private readonly token: () => string | null,
    private readonly transport: typeof fetch = fetch,
    allowHttp = import.meta.env.DEV || import.meta.env.MODE === 'development',
  ) {
    this.base = validateApiBase(baseUrl, allowHttp);
  }
  private async response(
    path: string,
    method: string,
    body?: unknown,
    signal?: AbortSignal,
  ): Promise<Response> {
    const token = this.token();
    if (!token) throw new ApiError("UNAUTHENTICATED", 401);
    const target = new URL(path, this.base);
    if (!path.startsWith("/api/v1/") || target.origin !== this.base.origin)
      throw new ApiError("INVALID_ENDPOINT");
    const headers = new Headers({ Authorization: `Bearer ${token}` });
    if (body !== undefined && !(body instanceof FormData))
      headers.set("Content-Type", "application/json");
    try {
      // Native browser fetch rejects an AdminApi instance as its receiver.
      // Invoke the transport as a plain function, preserving injected test fetch.
      const transport = this.transport;
      const response = await transport(target, {
        method,
        headers,
        redirect: "error",
        body:
          body === undefined
            ? undefined
            : body instanceof FormData
              ? body
              : JSON.stringify(body),
        signal: AbortSignal.any([
          AbortSignal.timeout(15000),
          ...(signal ? [signal] : []),
        ]),
      });
      if (this.token() !== token) throw new ApiError("SESSION_CHANGED");
      if (!response.ok) {
        const data = await response.json().catch(() => null);
        throw new ApiError(
          typeof data?.error?.code === "string"
            ? data.error.code
            : "REQUEST_FAILED",
          response.status,
          Array.isArray(data?.error?.fields) ? data.error.fields
            .filter((field: { path?: unknown; code?: unknown }) => typeof field?.path === 'string' && typeof field?.code === 'string')
            .map((field: { path: string; code: string }) => ({ path: field.path, code: field.code })) : [],
          typeof data?.requestId === 'string' ? data.requestId : undefined,
        );
      }
      return response;
    } catch (error) {
      if (error instanceof ApiError) throw error;
      throw new ApiError("NETWORK_ERROR");
    }
  }
  async request<T>(
    path: string,
    method = "GET",
    body?: unknown,
    signal?: AbortSignal,
  ): Promise<T> {
    const token = this.token();
    const response = await this.response(path, method, body, signal);
    if (response.status === 204) return undefined as T;
    const data: T = await response.json();
    if (this.token() !== token) throw new ApiError("SESSION_CHANGED");
    return data;
  }
  async image(id: string, signal?: AbortSignal): Promise<Blob> {
    return this.imageFrom(
      `/api/v1/media/${encodeURIComponent(id)}/content`,
      signal,
    );
  }
  async curriculumImage(slug: string, signal?: AbortSignal): Promise<Blob> {
    return this.imageFrom(
      `/api/v1/admin/curriculum/${encodeURIComponent(slug)}/cover`,
      signal,
    );
  }
  private async imageFrom(path: string, signal?: AbortSignal): Promise<Blob> {
    const token = this.token();
    const response = await this.response(path, "GET", undefined, signal);
    const blob = await response.blob();
    if (this.token() !== token) throw new ApiError("SESSION_CHANGED");
    if (
      !["image/jpeg", "image/png", "image/webp"].includes(blob.type) ||
      blob.size > imageLimit
    )
      throw new ApiError("INVALID_IMAGE");
    return blob;
  }
}
