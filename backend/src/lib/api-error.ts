export class ApiError extends Error {
  constructor(
    public readonly status: number,
    public readonly code: string,
    message: string,
    public readonly fields?: ReadonlyArray<{ path: string; code: string }>,
  ) {
    super(message);
    this.name = 'ApiError';
  }
}
