import { useCallback, useEffect, useState } from "react";

/**
 * Loads data whenever `key` changes; a null key loads nothing. Data belongs to
 * the key it was loaded for, so a slow old response never shows under a new key.
 * `reload` keeps the current data on screen until the new data arrives.
 */
export function useLoad<T>(key: string | null, load: () => Promise<T>) {
  const [state, setState] = useState<{ key: string; data?: T; error?: string }>();
  const [version, setVersion] = useState(0);

  useEffect(() => {
    if (key === null) return;
    let current = true;
    load().then(
      (data) => current && setState({ key, data }),
      (error: Error) => current && setState({ key, error: error.message }),
    );
    return () => {
      current = false;
    };
    // `key` describes everything `load` depends on.
  }, [key, version]);

  const reload = useCallback(() => setVersion((v) => v + 1), []);
  const settled = state !== undefined && state.key === key;
  return {
    data: settled ? state.data : undefined,
    error: settled ? state.error : undefined,
    loading: key !== null && !settled,
    reload,
  };
}
