import { useCallback, useEffect, useState } from "react";
import { Navigate, Outlet, Route, Routes, useLocation } from "react-router";
import { useAuth } from "./auth/AuthContext";
import { Starfield } from "./components/Starfield";
import { Crawl } from "./components/Cinematics";
import { ErrorPanel, Loading, TabBar } from "./components/ui";
import { Icon } from "./components/Icon";
import { useUpdateProfile } from "./lib/queries";
import { applyUpdate, useUpdateAvailable } from "./lib/sw";
import { onServerWaking } from "./lib/api";
import { Welcome } from "./pages/Welcome";
import { Onboarding } from "./pages/Onboarding";
import { Dashboard } from "./pages/Dashboard";
import { Missions } from "./pages/Missions";
import { MissionDetail } from "./pages/MissionDetail";
import { RunTracker } from "./pages/RunTracker";
import { LogRun } from "./pages/LogRun";
import { Logbook } from "./pages/Logbook";
import { RunDetailPage } from "./pages/RunDetail";
import { Galaxy } from "./pages/Galaxy";
import { Settings } from "./pages/Settings";
import { Soundtrack } from "./pages/Soundtrack";
import { Body } from "./pages/Body";
import { ForgeSessionPlayer, SessionPlayer, Sessions } from "./pages/Sessions";
import { Forge } from "./pages/Forge";
import { TrialPage } from "./pages/Trial";
import { ReportPage } from "./pages/Report";

function Shell() {
  return (
    <>
      <Outlet />
      <TabBar />
    </>
  );
}

function UpdateBanner() {
  const available = useUpdateAvailable();
  const loc = useLocation();
  if (!available || loc.pathname.startsWith("/run")) return null;
  return (
    <div className="update-banner">
      <Icon name="download" size={18} />
      <span className="grow">A new version of Rebel Run is ready.</span>
      <button className="btn btn--primary btn--sm" onClick={applyUpdate}>Update</button>
    </div>
  );
}

function WakingBanner() {
  const [waking, setWaking] = useState(false);
  useEffect(() => onServerWaking(setWaking), []);
  if (!waking) return null;
  return (
    <div className="update-banner waking-banner" role="status" aria-live="polite">
      <span className="waking-dot" aria-hidden="true" />
      <span className="grow small">Waking up base… the free server naps when idle. This can take up to a minute.</span>
    </div>
  );
}

export function App() {
  const { user, loading, error, refetch } = useAuth();
  const loc = useLocation();
  const { mutate: updateProfile } = useUpdateProfile();
  const [crawlDone, setCrawlDone] = useState(false);
  const finishCrawl = useCallback(() => {
    setCrawlDone(true);
    updateProfile({ intro_seen: true });
  }, [updateProfile]);

  const still = loc.pathname.startsWith("/run") || loc.pathname.startsWith("/forge/");
  let content;
  if (loading) content = <Loading />;
  else if (error && !user) content = <div className="page"><ErrorPanel message="Can't reach base. Check your connection." onRetry={refetch} /></div>;
  else if (!user) {
    content = (
      <Routes>
        <Route path="/register" element={<Welcome mode="register" />} />
        <Route path="*" element={<Welcome mode="login" />} />
      </Routes>
    );
  } else if (!user.profile.onboarded) {
    content = <Onboarding />;
  } else {
    content = (
      <>
        <Routes>
          <Route element={<Shell />}>
            <Route index element={<Dashboard />} />
            <Route path="/missions" element={<Missions />} />
            <Route path="/missions/:id" element={<MissionDetail />} />
            <Route path="/log" element={<LogRun />} />
            <Route path="/logbook" element={<Logbook />} />
            <Route path="/logbook/:id" element={<RunDetailPage />} />
            <Route path="/galaxy" element={<Galaxy />} />
            <Route path="/settings" element={<Settings />} />
            <Route path="/soundtrack" element={<Soundtrack />} />
            <Route path="/body" element={<Body />} />
            <Route path="/sessions" element={<Sessions />} />
            <Route path="/forge" element={<Forge />} />
            <Route path="/report" element={<ReportPage />} />
          </Route>
          <Route path="/run" element={<RunTracker />} />
          <Route path="/sessions/:code" element={<SessionPlayer />} />
          <Route path="/forge/session/:code" element={<ForgeSessionPlayer />} />
          <Route path="/forge/trial" element={<TrialPage />} />
          <Route path="/plan/edit" element={<Onboarding recalibrate />} />
          <Route path="/register" element={<Navigate to="/" replace />} />
          <Route path="*" element={<Navigate to="/" replace />} />
        </Routes>
        {!user.profile.intro_seen && !crawlDone && user.profile.race_date && (
          <Crawl
            name={user.display_name}
            ability={user.profile.ability}
            raceDate={user.profile.race_date}
            raceName={user.profile.race_name}
            weeks={Math.max(1, Math.round((new Date(user.profile.race_date).getTime() - Date.now()) / (7 * 86400000)))}
            onDone={finishCrawl}
          />
        )}
      </>
    );
  }

  return (
    <>
      <Starfield still={still} />
      <div className="nebula" aria-hidden="true" />
      <div className="app">
        <UpdateBanner />
        <WakingBanner />
        {content}
      </div>
    </>
  );
}
