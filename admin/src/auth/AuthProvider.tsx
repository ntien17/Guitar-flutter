import {
  createContext,
  useContext,
  useEffect,
  useMemo,
  useRef,
  useState,
  type ReactNode,
} from 'react';
import type { AuthPort, BrowserSession } from '../lib/auth';
import { AdminApi } from '../lib/api';
import type { Viewer } from '../types';

export function isActiveAdmin(viewer: Viewer | null, session: BrowserSession | null): boolean {
  return (
    !!viewer &&
    !!session &&
    viewer.id === session.user_id &&
    viewer.role === 'admin' &&
    viewer.roleSource === 'trusted_server' &&
    viewer.accountStatus === 'active' &&
    viewer.adminEnabled === true
  );
}
interface AuthContextValue {
  api: AdminApi;
  port: AuthPort;
  session: BrowserSession | null;
  viewer: Viewer | null;
  loading: boolean;
  error: unknown;
  retry(): void;
}
const AuthContext = createContext<AuthContextValue | null>(null);
export function useAuth() {
  const value = useContext(AuthContext);
  if (!value) throw new Error('AuthProvider missing');
  return value;
}
export function AuthProvider({
  port,
  base,
  children,
}: {
  port: AuthPort;
  base: string;
  children: ReactNode;
}) {
  const [session, setSession] = useState<BrowserSession | null>(null);
  const sessionRef = useRef<BrowserSession | null>(null);
  const [viewer, setViewer] = useState<Viewer | null>(null);
  const viewerRef = useRef<Viewer | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<unknown>(null);
  const [revision, setRevision] = useState(0);
  const api = useMemo(
    () => new AdminApi(base, () => sessionRef.current?.access_token ?? null),
    [base],
  );
  useEffect(() => {
    let alive = true;
    let version = 0;
    const accept = (value: BrowserSession | null) => {
      if (!alive) return;
      if (
        value &&
        sessionRef.current?.user_id === value.user_id &&
        sessionRef.current?.access_token === value.access_token
      ) {
        return;
      }
      version++;
      sessionRef.current = value;
      if (!value || value.user_id !== viewerRef.current?.id) {
        viewerRef.current = null;
        setViewer(null);
        setError(null);
        setLoading(!!value);
      }
      setSession(value);
    };
    const unsubscribe = port.subscribe(accept);
    const start = version;
    port
      .getSession()
      .then((value) => {
        if (version === start) accept(value);
      })
      .catch(() => {
        if (alive) {
          setLoading(false);
          setError(new Error('Session restore failed'));
        }
      });
    return () => {
      alive = false;
      sessionRef.current = null;
      viewerRef.current = null;
      unsubscribe();
    };
  }, [port]);
  useEffect(() => {
    if (!session) return;
    let alive = true;
    const sameVerifiedUser = viewerRef.current?.id === session.user_id;
    if (!sameVerifiedUser) {
      setLoading(true);
      setViewer(null);
    }
    setError(null);
    api
      .request<{ data: Viewer }>('/api/v1/auth/me')
      .then((result) => {
        if (alive) {
          viewerRef.current = result.data;
          setViewer(result.data);
        }
      })
      .catch((value: unknown) => {
        if (alive) {
          viewerRef.current = null;
          setViewer(null);
          setError(value);
        }
      })
      .finally(() => {
        if (alive) setLoading(false);
      });
    return () => {
      alive = false;
    };
  }, [session, api, revision]);
  return (
    <AuthContext.Provider
      value={{
        api,
        port,
        session,
        viewer,
        loading,
        error,
        retry: () => setRevision((value) => value + 1),
      }}
    >
      {children}
    </AuthContext.Provider>
  );
}
