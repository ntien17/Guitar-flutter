import { createHashRouter, RouterProvider, Navigate } from "react-router-dom";
import { lazy, useEffect, useState } from "react";
import { isActiveAdmin, useAuth } from "./auth/AuthProvider";
import { Login } from "./pages/Login";
import { AdminShell } from "./components/AdminShell";
import { DashboardPage } from "./pages/Dashboard";
import { LessonList } from "./pages/LessonList";
import { ErrorNotice, Loading } from "./components/common";
const ExercisesPage = lazy(async () => ({
  default: (await import("./pages/Exercises")).ExercisesPage,
}));
const UsersPage = lazy(async () => ({
  default: (await import("./pages/Users")).UsersPage,
}));
const CurriculumPage = lazy(async () => ({
  default: (await import("./pages/Curriculum")).CurriculumPage,
}));
const LessonEditor = lazy(async () => ({
  default: (await import("./pages/LessonEditor")).LessonEditor,
}));
const LessonDetail = lazy(async () => ({ default: (await import('./pages/LessonDetail')).LessonDetail }));
const MediaLibrary = lazy(async () => ({
  default: (await import("./pages/MediaLibrary")).MediaLibrary,
}));
const ChordsPage = lazy(async () => ({default:(await import('./pages/Chords')).ChordsPage}));
const SongsPage = lazy(async () => ({default:(await import('./pages/Songs')).SongsPage}));
const SongEditor = lazy(async () => ({default:(await import('./pages/Songs')).SongEditor}));

export function AdminApp() {
  const auth = useAuth();
  if (auth.loading)
    return (
      <div className="auth-wait">
        <Loading />
      </div>
    );
  if (!auth.session) return <Login />;
  if (auth.error || !isActiveAdmin(auth.viewer, auth.session))
    return (
      <main className="access-denied panel">
        <h1>Chưa thể truy cập quản trị</h1>
        {auth.error ? (
          <ErrorNotice error={auth.error} retry={auth.retry} />
        ) : (
          <p>Tài khoản chưa có quyền Admin đang hoạt động từ backend.</p>
        )}
        <button
          onClick={() => {
            void auth.port.signOut().catch(auth.retry);
          }}
        >
          Đăng xuất
        </button>
      </main>
    );
  return <AdminRoutes />;
}

// Keep the same hash URLs and Auth gate; the data router enables a real
// navigation blocker for Back/Forward as well as sidebar links.
function AdminRoutes() {
  const [router, setRouter] = useState<ReturnType<typeof createHashRouter> | null>(null);
  useEffect(() => {
    const next = createHashRouter([{ element: <AdminShell />, children: [
      { index: true, element: <DashboardPage /> },
      { path: 'lessons', element: <LessonList /> },
      { path: 'lessons/new', element: <LessonEditor /> },
      { path: 'lessons/:id', element: <LessonEditor /> },
      { path: 'lessons/:id/view', element: <LessonDetail /> },
      { path: 'media', element: <MediaLibrary /> },
      { path: 'chords', element: <ChordsPage /> },
      { path: 'songs', element: <SongsPage /> },
      { path: 'songs/new', element: <SongEditor /> },
      { path: 'songs/:id', element: <SongEditor /> },
      { path: 'exercises', element: <ExercisesPage /> },
      { path: 'users', element: <UsersPage /> },
      { path: 'curriculum', element: <CurriculumPage /> },
      { path: '*', element: <Navigate to="/" replace /> },
    ] }]);
    setRouter(next);
    return () => next.dispose();
  }, []);
  return router ? <RouterProvider router={router} /> : <Loading />;
}
