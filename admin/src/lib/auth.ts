import { createClient } from '@supabase/supabase-js';
export interface BrowserSession {
  access_token: string;
  user_id: string;
}
export interface AuthPort {
  getSession(): Promise<BrowserSession | null>;
  subscribe(listener: (session: BrowserSession | null) => void): () => void;
  signIn(email: string, password: string): Promise<void>;
  signOut(): Promise<void>;
}
export function validatePublicKey(key: string): boolean {
  if (/^sb_publishable_[A-Za-z0-9_-]+$/.test(key)) return true;
  try {
    return (
      key.split('.').length === 3 &&
      JSON.parse(atob(key.split('.')[1]!.replace(/-/g, '+').replace(/_/g, '/'))).role === 'anon'
    );
  } catch {
    return false;
  }
}
export function realAuth(url: string, key: string): AuthPort {
  const parsed = new URL(url);
  if (
    (parsed.protocol !== 'https:' &&
      !(import.meta.env.DEV && ['localhost', '127.0.0.1'].includes(parsed.hostname))) ||
    parsed.username ||
    parsed.password ||
    parsed.search ||
    parsed.hash ||
    parsed.pathname !== '/' ||
    !validatePublicKey(key)
  ) {
    throw new Error('Invalid public Supabase configuration');
  }
  const client = createClient(url, key, { auth: { detectSessionInUrl: false } });
  const session = (
    value: { access_token: string; user: { id: string } } | null,
  ): BrowserSession | null =>
    value ? { access_token: value.access_token, user_id: value.user.id } : null;
  return {
    async getSession() {
      const result = await client.auth.getSession();
      if (result.error) throw result.error;
      return session(result.data.session);
    },
    subscribe(listener) {
      const { data } = client.auth.onAuthStateChange((_event, value) => listener(session(value)));
      return () => data.subscription.unsubscribe();
    },
    async signIn(email, password) {
      const result = await client.auth.signInWithPassword({ email: email.trim(), password });
      if (result.error) throw new Error('Login failed');
    },
    async signOut() {
      const result = await client.auth.signOut({ scope: 'local' });
      if (result.error) throw new Error('Logout failed');
    },
  };
}
