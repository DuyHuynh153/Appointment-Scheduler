import { useEffect, useState } from "react";

const systemDark = window.matchMedia("(prefers-color-scheme: dark)");

// index.html applies a saved choice to the root element before the first paint.
const chosenTheme = () => document.documentElement.style.colorScheme;

/** Follows the system theme until the user picks one; the choice is remembered. */
export function ThemeSwitch() {
  const [dark, setDark] = useState(() =>
    chosenTheme() ? chosenTheme() === "dark" : systemDark.matches,
  );

  useEffect(() => {
    const follow = () => {
      if (!chosenTheme()) setDark(systemDark.matches);
    };
    systemDark.addEventListener("change", follow);
    return () => systemDark.removeEventListener("change", follow);
  }, []);

  function toggle() {
    const theme = dark ? "light" : "dark";
    setDark(!dark);
    document.documentElement.style.colorScheme = theme;
    localStorage.setItem("theme", theme);
  }

  return (
    <button type="button" role="switch" aria-checked={dark} className="switch" onClick={toggle}>
      Dark mode
      <span className="track" />
    </button>
  );
}
