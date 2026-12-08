import { useEffect, useRef, useState, type CSSProperties } from 'react';
import {
  AlertCircle, ArrowLeft, Bell, CalendarDays, Car, Check, CheckCircle2, ChevronDown, Clock3,
  ExternalLink, Info, ListChecks, MapPin, PackageCheck, PencilLine, Phone, ShieldCheck, Sparkles,
} from 'lucide-react';
import {
  activities, findActivity, people, readPrototypeState, routines, writePrototypeState,
  type Activity, type ActivityVisual, type ChangeProposal, type FamilyPlanDetail, type PrototypeState,
} from '@/lib/prototype';
import {
  captureDraftStorageKey, createCaptureDraft, parseCaptureDraft, readCaptureDraft,
  readSavedDetailReceipt, savedDetailReceiptStorageKey,
  type InputOrigin,
} from '@/lib/capture';

type Screen = 'today' | 'activity' | 'capture' | 'capture-review' | 'routines' | 'plan' | 'review-queue' | 'review-detail' | 'summary';
interface Props { screen: Screen; activityId?: string; proposalId?: string; }
type Notice = { message: string; undo?: () => void } | null;

const statusLabels = { attention: 'Needs a detail', ready: 'Ready', happening: 'Happening now', later: 'Later today', done: 'Done' };

function PersonChip({ activity, visual }: { activity: Activity; visual?: ActivityVisual }) {
  return <span className={`person-chip person-${activity.person.tone}`}><span aria-hidden="true">{visual?.emoji ?? activity.person.emoji}</span>{activity.person.name}</span>;
}

function StatusBadge({ activity, ready = false }: { activity: Activity; ready?: boolean }) {
  const status = ready && activity.status === 'attention' ? 'ready' : activity.status;
  const Icon = status === 'attention' ? AlertCircle : status === 'happening' ? Clock3 : Check;
  return <span className={`status status-${status}`}><Icon aria-hidden="true" size={15} />{statusLabels[status]}</span>;
}

function SourceBadge({ activity }: { activity: Activity }) {
  return <span className="source-badge"><CalendarDays aria-hidden="true" size={15} />From family calendar · {activity.source.freshness}</span>;
}

function NoticeBar({ notice }: { notice: Notice }) {
  if (!notice) return null;
  return <div className="save-notice" role="status"><CheckCircle2 aria-hidden="true" size={18} /><span>{notice.message}</span>{notice.undo && <button type="button" onClick={notice.undo}>Undo</button>}</div>;
}

function DayRail() {
  return <nav className="day-rail" aria-label="Choose a day">
    <button className="day-step" type="button" aria-label="Previous day">‹</button>
    <div className="day-scroll">
      {['MON 17', 'TUE 18', 'WED 19', 'TODAY 20', 'FRI 21', 'SAT 22', 'SUN 23'].map((day) => <button className={day.startsWith('TODAY') ? 'active-day' : ''} type="button" key={day} aria-current={day.startsWith('TODAY') ? 'date' : undefined}><span>{day.split(' ')[0]}</span><strong>{day.split(' ')[1]}</strong></button>)}
    </div>
    <button className="day-step" type="button" aria-label="Next day">›</button>
  </nav>;
}

function SourceFacts({ activity, compact = false }: { activity: Activity; compact?: boolean }) {
  const place = compact ? activity.source.place.split(',').slice(0, 2).join(',') : activity.source.place;
  return <dl className="fact-list">
    <div><dt><Clock3 aria-hidden="true" size={17} />Time</dt><dd>{activity.source.time}–{activity.source.endTime}</dd></div>
    <div><dt><MapPin aria-hidden="true" size={17} />Place</dt><dd>{place}</dd></div>
  </dl>;
}

function PackingRows({ activity, state, setState, setNotice }: { activity: Activity; state: PrototypeState; setState: (state: PrototypeState) => void; setNotice: (notice: Notice) => void }) {
  function toggle(itemId: string, label: string) {
    const key = `${activity.id}:${itemId}`;
    const previous = Boolean(state.packed[key]);
    const next = { ...state, packed: { ...state.packed, [key]: !previous } };
    setState(next);
    setNotice({ message: `${label} marked ${previous ? 'not packed' : 'packed'}.`, undo: () => { const restored = { ...next, packed: { ...next.packed, [key]: previous } }; setState(restored); setNotice({ message: `${label} restored.` }); } });
  }
  return <div className="packing-rows">{activity.packing.map((item) => {
    const key = `${activity.id}:${item.id}`;
    return <label className="packing-row" key={item.id}><input type="checkbox" checked={Boolean(state.packed[key])} onChange={() => toggle(item.id, item.label)} /><span>{item.label}</span></label>;
  })}</div>;
}

function ActivityCard({ activity, detail, visual, primary = false, showTitle = true }: { activity: Activity; detail?: FamilyPlanDetail; visual?: ActivityVisual; primary?: boolean; showTitle?: boolean }) {
  const hasDetail = Boolean(detail?.arrival || activity.localDetail);
  const style = visual ? ({ '--person-accent': visual.color } as CSSProperties) : undefined;
  return <article id={`activity-${activity.slug}`} tabIndex={-1} className={`activity-card person-card-${activity.person.tone} ${primary ? 'activity-card-next' : ''}`} style={style} aria-label={showTitle ? undefined : `${activity.person.name}: ${activity.source.title}`}>
    <div className="activity-top"><PersonChip activity={activity} visual={visual} /><StatusBadge activity={activity} ready={hasDetail} /></div>
    {showTitle && <h3><a href={`/activity/${activity.slug}`}>{activity.source.title}</a></h3>}
    {!hasDetail && activity.status === 'attention' && <div className="local-callout"><AlertCircle aria-hidden="true" /><div><strong>Arrival instructions are missing</strong><p>Add the entrance and pickup spot before leaving.</p></div></div>}
    {hasDetail && <div className="local-callout local-ready"><ShieldCheck aria-hidden="true" /><div><strong>Saved in Minder</strong><p>{detail?.arrival ?? activity.localDetail}</p></div></div>}
    <SourceFacts activity={activity} compact />
    {activity.leaveBy && <p className="leave-by"><strong>Leave by {activity.leaveBy}</strong></p>}
    {primary && <div className="card-actions"><a className="button button-primary" data-primary-action href={`/capture?activity=${encodeURIComponent(activity.id)}`}><PencilLine aria-hidden="true" size={18} />{hasDetail ? 'Edit arrival detail' : 'Add arrival detail'}</a><a className="button button-maps" href={`https://www.google.com/maps/search/?api=1&query=${encodeURIComponent(activity.source.place)}`} target="_blank" rel="noreferrer" aria-label={`Open ${activity.source.place} in Google Maps, new tab`}><MapPin aria-hidden="true" size={18} />Open Maps</a></div>}
  </article>;
}

function CompactActivityRow({ activity, detail, visual }: { activity: Activity; detail?: FamilyPlanDetail; visual?: ActivityVisual }) {
  const style = visual ? ({ '--person-accent': visual.color } as CSSProperties) : undefined;
  return <article id={`activity-${activity.slug}`} tabIndex={-1} className={`compact-activity person-card-${activity.person.tone}`} style={style}>
    <span className="compact-activity-mark" aria-hidden="true">{visual?.emoji ?? activity.person.emoji}</span>
    <div className="compact-activity-main"><div className="compact-activity-meta"><span>{activity.person.name}</span><StatusBadge activity={activity} ready={Boolean(detail?.arrival || activity.localDetail)} /></div><h3><a href={`/activity/${activity.slug}`}>{activity.source.title}</a></h3><p>{activity.source.time}–{activity.source.endTime} · {activity.source.place.split(',')[0]}</p></div>
    {activity.leaveBy && <span className="compact-leave">Leave {activity.leaveBy}</span>}
  </article>;
}

function TodayScreen({ state, setState }: { state: PrototypeState; setState: (state: PrototypeState) => void }) {
  const [notice, setNotice] = useState<Notice>(null);
  const [personFilter, setPersonFilter] = useState<'all' | Activity['person']['id']>('all');
  const [utility, setUtility] = useState<'car' | 'info' | 'contacts' | null>(null);
  const [leaveAlert, setLeaveAlert] = useState(false);
  const visible = personFilter === 'all' ? activities : activities.filter((activity) => activity.person.id === personFilter);
  const rightNow = visible.find((activity) => activity.status === 'happening');
  const next = visible.find((activity) => activity.status === 'attention') ?? visible.find((activity) => activity.status === 'later') ?? rightNow ?? visible[0];
  const later = visible.filter((activity) => activity.id !== next?.id && activity.id !== rightNow?.id && activity.status !== 'done');
  useEffect(() => {
    const changedId = new URLSearchParams(window.location.search).get('changed');
    const changedActivity = activities.find((activity) => activity.id === changedId);
    if (!changedActivity) return;

    const receipt = readSavedDetailReceipt(window.sessionStorage.getItem(savedDetailReceiptStorageKey));
    window.sessionStorage.removeItem(savedDetailReceiptStorageKey);
    const focusChangedActivity = () => window.requestAnimationFrame(() => {
      const target = document.getElementById(`activity-${changedActivity.slug}`);
      target?.focus({ preventScroll: true });
      target?.scrollIntoView({ behavior: 'smooth', block: 'center' });
    });
    const undo = receipt?.occurrenceId === changedActivity.id ? () => {
      const current = readPrototypeState();
      const details = { ...current.details };
      if (receipt.previousDetail) details[changedActivity.id] = receipt.previousDetail;
      else delete details[changedActivity.id];
      setState({ ...current, details });
      setNotice({ message: 'Saved detail restored to its previous value. Family calendar unchanged.' });
      focusChangedActivity();
    } : undefined;

    setNotice({ message: 'Change saved locally. Family calendar unchanged.', undo });
    window.history.replaceState({}, '', window.location.pathname);
    focusChangedActivity();
  }, []);
  return <div className="screen-stack today-screen">
    <header className="page-heading today-heading"><p className="eyebrow">Pilot family</p><h1>Harper’s Day</h1><p className="today-date">Thursday, Aug 20</p></header>
    <DayRail />
    <nav className="person-filter" aria-label="Filter activities by person">
      <button type="button" className={personFilter === 'all' ? 'active-filter' : ''} aria-pressed={personFilter === 'all'} onClick={() => setPersonFilter('all')}>All kids</button>
      {people.map((person) => <button type="button" key={person.id} className={`person-${person.tone} ${personFilter === person.id ? 'active-filter' : ''}`} aria-pressed={personFilter === person.id} onClick={() => setPersonFilter(person.id)}><span aria-hidden="true">{person.emoji}</span>{person.name}</button>)}
    </nav>
    <div className="day-utilities" aria-label="Day shortcuts">
      <button type="button" aria-pressed={utility === 'car'} onClick={() => setUtility(utility === 'car' ? null : 'car')}><Car aria-hidden="true" size={17} />Car</button>
      <button type="button" aria-pressed={utility === 'info'} onClick={() => setUtility(utility === 'info' ? null : 'info')}><Sparkles aria-hidden="true" size={17} />Quick info</button>
      <button type="button" aria-pressed={utility === 'contacts'} onClick={() => setUtility(utility === 'contacts' ? null : 'contacts')}><Phone aria-hidden="true" size={17} />Contacts</button>
      <a href="/capture"><span aria-hidden="true">＋</span>Add to Minder</a>
    </div>
    {utility && <section className="utility-panel" aria-live="polite"><Info aria-hidden="true" size={18} /><div>{utility === 'car' && <><strong>Car view</strong><p>Next departure, drive estimate, and destination stay together.</p></>}{utility === 'info' && <><strong>Quick info</strong><p>{next ? `${next.source.title} starts at ${next.source.time}.` : 'No upcoming activity in this view.'}</p></>}{utility === 'contacts' && <><strong>Family contacts</strong><p>Contact setup will use family-approved details. No real contacts are stored in this prototype.</p></>}</div></section>}
    <NoticeBar notice={notice} />
    {rightNow && rightNow.id !== next?.id && <section aria-labelledby="right-now" className="right-now-hero"><div className="section-heading"><div><p className="section-kicker">Right now</p><h2 id="right-now"><a href={`/activity/${rightNow.slug}`}>{rightNow.source.title}</a></h2></div><span className="time-away">Ends {rightNow.source.endTime}</span></div><ActivityCard activity={rightNow} detail={state.details[rightNow.id]} visual={state.visuals[rightNow.id]} showTitle={false} /></section>}
    {next && <div className="support-grid" aria-label="Preparation for the next activity">
      <details className="support-card"><summary><span><PackageCheck aria-hidden="true" /><span><small>Before you go</small><strong>Don’t forget</strong></span></span><ChevronDown aria-hidden="true" size={18} /></summary><PackingRows activity={next} state={state} setState={setState} setNotice={setNotice} /></details>
      <details className="support-card"><summary><span><ListChecks aria-hidden="true" /><span><small>Extra context</small><strong>Notes & reminders</strong></span></span><ChevronDown aria-hidden="true" size={18} /></summary><p>{state.details[next.id]?.handoff ?? next.handoff ?? 'No extra reminder for this activity.'}</p></details>
    </div>}
    {next ? <section aria-labelledby="coming-up" className="coming-up-section"><div className="section-heading"><div><p className="section-kicker">Coming up</p><h2 id="coming-up">Next stops</h2></div></div><div className="upcoming-lead"><div className="upcoming-lead-heading"><div><p className="upcoming-person">{state.visuals[next.id]?.emoji ?? next.person.emoji} {next.person.name}</p><h3><a href={`/activity/${next.slug}`}>{next.source.title}</a></h3><p className="starts-at">Starts {next.source.time}</p></div><span className="time-away">in 45 min</span></div><div className="travel-callout"><Car aria-hidden="true" /><div><strong>Leave in 12 min · {next.leaveBy ?? '4:05 PM'}</strong><p>18 min estimated drive · includes a small arrival buffer</p></div><button type="button" aria-pressed={leaveAlert} onClick={() => { setLeaveAlert(!leaveAlert); setNotice({ message: !leaveAlert ? 'Prototype leave alert turned on.' : 'Prototype leave alert turned off.' }); }}><Bell aria-hidden="true" size={17} />{leaveAlert ? 'Alert on' : 'Set alert'}</button></div><ActivityCard activity={next} detail={state.details[next.id]} visual={state.visuals[next.id]} primary showTitle={false} /></div>{later.length > 0 && <div className="later-list"><div className="later-label"><span>Later today</span><span>{later.length} more</span></div><div className="compact-activity-list">{later.map((activity) => <CompactActivityRow key={activity.id} activity={activity} detail={state.details[activity.id]} visual={state.visuals[activity.id]} />)}</div></div>}</section> : <section className="empty-day"><h2>No activities for this person</h2><p>Choose another person or return to All kids.</p></section>}
    <details className="completed-group"><summary><span>Completed today</span><span>{visible.filter((activity) => activity.status === 'done').length} activities <ChevronDown aria-hidden="true" size={18} /></span></summary>{visible.filter((activity) => activity.status === 'done').map((activity) => <ActivityCard key={activity.id} activity={activity} detail={state.details[activity.id]} visual={state.visuals[activity.id]} />)}</details>
  </div>;
}

function ActivityScreen({ activity, state, setState }: { activity: Activity; state: PrototypeState; setState: (state: PrototypeState) => void }) {
  const [notice, setNotice] = useState<Notice>(null);
  const [confirm, setConfirm] = useState(false);
  const detail = state.details[activity.id];
  const arrival = detail?.arrival ?? activity.localDetail;
  const visual = state.visuals[activity.id] ?? { emoji: activity.person.emoji, color: activity.person.tone === 'a' ? '#ef4b9a' : activity.person.tone === 'b' ? '#edb500' : '#159ac7' };
  function setVisual(next: ActivityVisual) { setState({ ...state, visuals: { ...state.visuals, [activity.id]: next } }); setNotice({ message: 'Activity look saved locally. Family calendar unchanged.' }); }
  function remove() { const previous = detail; const details = { ...state.details }; delete details[activity.id]; const next = { ...state, details }; setState(next); setConfirm(false); setNotice({ message: 'Local detail removed. Family calendar unchanged.', undo: previous ? () => { setState({ ...next, details: { ...next.details, [activity.id]: previous } }); setNotice({ message: 'Local detail restored.' }); } : undefined }); }
  return <div className="narrow-screen">
    <a className="back-link" href="/today"><ArrowLeft aria-hidden="true" size={18} />Back to today</a>
    <header className="page-heading"><div className="activity-top"><PersonChip activity={activity} visual={visual} /><StatusBadge activity={activity} ready={Boolean(arrival)} /></div><h1>{activity.source.title}</h1></header>
    <NoticeBar notice={notice} />
    <div className="detail-grid">
      <section className="detail-panel local-panel" aria-labelledby="local-heading"><p className="section-kicker">Saved in Minder</p><h2 id="local-heading">For the caregiver</h2><p className={arrival ? 'detail-value' : 'empty-detail'}>{arrival ?? 'No arrival instructions yet.'}</p>{activity.handoff && <p><strong>Handoff:</strong> {activity.handoff}</p>}<h3>Activity look</h3><div className="visual-picker" aria-label="Choose activity emoji and color"><div className="emoji-picker">{['🌸', '⚡', '🐬', '🚗', '🎒', '⭐'].map((emoji) => <button type="button" key={emoji} aria-label={`Use ${emoji} for this activity`} aria-pressed={visual.emoji === emoji} onClick={() => setVisual({ ...visual, emoji })}>{emoji}</button>)}</div><label className="color-picker">Activity color <input type="color" value={visual.color} onChange={(event) => setVisual({ ...visual, color: event.target.value })} /></label></div><h3>Things to bring</h3><PackingRows activity={activity} state={state} setState={setState} setNotice={setNotice} /><a className="button button-primary" data-primary-action href={`/capture?activity=${encodeURIComponent(activity.id)}`}>{arrival ? 'Edit Minder detail' : 'Add to Minder'}</a>{detail && !confirm && <button className="button button-quiet" type="button" onClick={() => setConfirm(true)}>Remove from Minder</button>}{confirm && <div className="remove-confirmation" role="group" aria-label="Confirm removal"><strong>Remove this detail from Minder?</strong><p>The family calendar stays unchanged.</p><button className="button button-danger" type="button" onClick={remove}>Remove from Minder</button><button className="button button-secondary" type="button" onClick={() => setConfirm(false)}>Keep in Minder</button></div>}</section>
      <section className="detail-panel source-panel" aria-labelledby="source-heading"><SourceBadge activity={activity} /><h2 id="source-heading">Family calendar facts</h2><SourceFacts activity={activity} /><p><strong>Recurrence:</strong> {activity.source.recurrence}</p><a className="button button-secondary" href={`https://www.google.com/maps/search/?api=1&query=${encodeURIComponent(activity.source.place)}`} target="_blank" rel="noreferrer" aria-label={`Open ${activity.source.place} in Google Maps, new tab`}>Open in Maps <ExternalLink aria-hidden="true" size={16} /></a></section>
    </div>
    <section className="history-panel"><h2>Change history</h2><p>{detail ? 'A detail was added to Minder. Family calendar unchanged.' : 'No Minder changes for this activity.'}</p></section>
  </div>;
}

function CaptureScreen({ activity, state }: { activity: Activity; state: PrototypeState }) {
  const currentArrival = state.details[activity.id]?.arrival ?? activity.localDetail ?? '';
  const [text, setText] = useState(currentArrival);
  const [origin, setOrigin] = useState<InputOrigin>('unknown-text');
  const [error, setError] = useState('');
  const errorRef = useRef<HTMLDivElement>(null);
  function review() {
    if (!text.trim()) {
      setError('Add the instruction you want to review.');
      window.requestAnimationFrame(() => errorRef.current?.focus());
      return;
    }
    const draft = createCaptureDraft({ occurrenceId: activity.id, text, origin, intentHint: 'arrival' });
    window.sessionStorage.setItem(captureDraftStorageKey, JSON.stringify(draft));
    window.location.assign('/capture-review');
  }
  return <div className="narrow-screen"><a className="back-link" href="/today"><ArrowLeft aria-hidden="true" size={18} />Back to today</a><header className="page-heading"><p className="eyebrow">Add to Minder</p><h1>{currentArrival ? 'Edit arrival details' : 'Add arrival details'}</h1><p>Paste a parent message, type it, or use the dictation key on your keyboard.</p></header>{error && <div className="error-summary" role="alert" ref={errorRef} tabIndex={-1}><AlertCircle aria-hidden="true" />{error}</div>}<section className="review-panel"><div className="context-chip"><PersonChip activity={activity} /><span>For {activity.source.title} today</span></div><label className="field-group" htmlFor="capture-text"><strong>Arrival instructions</strong><textarea id="capture-text" rows={7} value={text} onPaste={() => setOrigin('pasted')} onChange={(event) => { setText(event.target.value); setError(''); }} aria-invalid={Boolean(error)} aria-describedby="capture-help" /><span className="field-help" id="capture-help">Typing and keyboard dictation use the same private text field. The browser cannot reliably tell them apart. This prototype does not save audio.</span></label><div className="review-actions"><button className="button button-primary" data-primary-action type="button" onClick={review}>Review what Minder found</button><button className="button button-secondary" type="button" onClick={() => { setText(''); setOrigin('unknown-text'); }}>Clear</button><a className="text-link" href="/today">Cancel</a></div></section></div>;
}

function CaptureReviewScreen({ state, setState }: { state: PrototypeState; setState: (state: PrototypeState) => void }) {
  const fallback = createCaptureDraft({ occurrenceId: activities[0].id, text: 'Use the east entrance. Pickup is beside field 2.', origin: 'unknown-text', intentHint: 'arrival' });
  const [draft] = useState(() => readCaptureDraft(
    typeof window === 'undefined' ? null : window.sessionStorage.getItem(captureDraftStorageKey),
    fallback,
  ));
  const [value, setValue] = useState(draft.text);
  const [error, setError] = useState('');
  const errorRef = useRef<HTMLDivElement>(null);
  const parsed = parseCaptureDraft({ ...draft, text: value });
  const activity = findActivity(draft.occurrenceId);
  const blocked = parsed.unresolved[0];
  function save() {
    if (blocked || !value.trim()) {
      setError(blocked?.message ?? 'Add arrival instructions before saving.');
      window.requestAnimationFrame(() => errorRef.current?.focus());
      return;
    }
    const detail: FamilyPlanDetail = { occurrenceId: activity.id, arrival: value.trim(), updatedAt: new Date().toISOString() };
    window.sessionStorage.setItem(savedDetailReceiptStorageKey, JSON.stringify({ schemaVersion: 1, occurrenceId: activity.id, previousDetail: state.details[activity.id], savedAt: detail.updatedAt }));
    window.sessionStorage.removeItem(captureDraftStorageKey);
    setState({ ...state, details: { ...state.details, [activity.id]: detail } });
    window.location.assign(`/today?changed=${encodeURIComponent(activity.id)}`);
  }
  return <div className="narrow-screen"><a className="back-link" href={`/capture?activity=${encodeURIComponent(activity.id)}`}><ArrowLeft aria-hidden="true" size={18} />Back to add to Minder</a><header className="page-heading"><p className="eyebrow">Minder found a change</p><h1>Review before saving</h1><p>Check the exact words that Minder will save for this activity.</p></header>{(error || blocked) && <div className="error-summary" role="alert" ref={errorRef} tabIndex={-1}><AlertCircle aria-hidden="true" />{error || blocked?.message}</div>}<section className="review-panel"><div className="scope-box"><Sparkles aria-hidden="true" /><div><strong>This activity only</strong><p>{activity.source.title} · {activity.source.time}. Family calendar unchanged.</p></div></div>{state.details[activity.id]?.arrival && <div className="current-value"><span>Currently in Minder</span><p>{state.details[activity.id].arrival}</p></div>}<label className="field-group" htmlFor="proposal-value"><strong>Arrival instructions to save</strong><textarea id="proposal-value" rows={5} value={value} onChange={(event) => { setValue(event.target.value); setError(''); }} aria-invalid={Boolean(error || blocked)} aria-describedby="proposal-help" /><span className="field-help" id="proposal-help">This exact text will be saved in Minder. {draft.origin.kind === 'pasted' ? 'Added from pasted text.' : 'Entered as text; typing and keyboard dictation cannot be distinguished.'}</span></label><div className="review-actions"><button className="button button-primary" data-primary-action type="button" onClick={save} disabled={Boolean(blocked)}>Save to Minder</button><button className="button button-secondary" type="button" onClick={() => setValue('')}>Clear</button><a className="text-link" href="/today">Cancel</a></div></section></div>;
}

function RoutinesScreen({ state, setState }: { state: PrototypeState; setState: (state: PrototypeState) => void }) {
  const [selected, setSelected] = useState(routines[0]); const [notice, setNotice] = useState<Notice>(null);
  function useToday() { const activity = activities[0]; const previous = state.details[activity.id]; const nextDetail: FamilyPlanDetail = { occurrenceId: activity.id, arrival: previous?.arrival, handoff: selected.handoff, packingItemIds: selected.packing.map((item) => item.id), updatedAt: new Date().toISOString() }; const next = { ...state, details: { ...state.details, [activity.id]: nextDetail } }; setState(next); setNotice({ message: 'Packing routine added to today in Minder.', undo: () => { const details = { ...next.details }; if (previous) details[activity.id] = previous; else delete details[activity.id]; setState({ ...next, details }); setNotice({ message: 'Routine removed from today.' }); } }); }
  return <div className="wide-screen"><header className="page-heading"><p className="eyebrow">Reusable prep</p><h1>Routines</h1><p>Save the packing and handoff details that repeat.</p></header><NoticeBar notice={notice} /><div className="master-detail"><section className="routine-list" aria-label="Saved routines">{routines.map((routine) => <button type="button" className={selected.id === routine.id ? 'selected-routine' : ''} onClick={() => setSelected(routine)} key={routine.id}><span className="routine-icon"><ListChecks aria-hidden="true" /></span><span><strong>{routine.title}</strong><small>{routine.activityKind} · {routine.nextUse}</small></span></button>)}</section><section className="detail-panel"><p className="section-kicker">Minder routine</p><h2>{selected.title}</h2><p>These reusable details are not calendar events.</p><h3>Things to bring</h3><ul className="plain-list">{selected.packing.map((item) => <li key={item.id}><PackageCheck aria-hidden="true" size={18} />{item.label}</li>)}</ul><h3>Handoff</h3><p>{selected.handoff}</p><button className="button button-primary" data-primary-action type="button" onClick={useToday}>Use for today</button></section></div></div>;
}

function PlanScreen({ state }: { state: PrototypeState }) {
  const pending = Object.values(state.proposals).filter((proposal) => proposal.status === 'pending-review').length;
  return <div className="screen-stack plan-screen"><header className="page-heading"><p className="eyebrow">Parent view · Pilot family</p><h1>Plan</h1><p>Upcoming calendar activities and the details saved in Minder.</p></header><DayRail />{pending > 0 && <div className="plan-action"><div><strong>{pending} changes need review</strong><p>Decide before the next handoff.</p></div><a className="button button-primary" data-primary-action href="/review">Review changes</a></div>}<section aria-labelledby="plan-list"><div className="section-heading"><div><p className="section-kicker">Today</p><h2 id="plan-list">Upcoming activities</h2></div></div><div className="card-list">{activities.filter((activity) => activity.status !== 'done').map((activity) => <ActivityCard key={activity.id} activity={activity} detail={state.details[activity.id]} />)}</div></section></div>;
}

function ReviewQueueScreen({ state }: { state: PrototypeState }) {
  const pending = Object.values(state.proposals).filter((proposal) => proposal.status === 'pending-review');
  const resolved = Object.values(state.proposals).filter((proposal) => proposal.status !== 'pending-review');
  return <div className="narrow-screen"><header className="page-heading"><p className="eyebrow">Parent decision queue</p><h1>Review changes</h1><p>{pending.length ? `${pending.length} changes need your review.` : 'You are all caught up.'}</p></header><div className="proposal-list">{pending.map((proposal, index) => { const activity = findActivity(proposal.occurrenceId); return <article className="proposal-card" key={proposal.id}><div className="activity-top"><span className="status status-attention"><AlertCircle aria-hidden="true" size={15} />Needs your review</span><span className="scope-pill">This activity only</span></div><h2>{activity.source.title}</h2><p className="proposal-value">“{proposal.proposedValue}”</p><p>{activity.source.time} · {proposal.submittedBy} · {proposal.submittedAt}</p><a className={`button ${index === 0 ? 'button-primary' : 'button-secondary'}`} data-primary-action={index === 0 ? true : undefined} href={`/review/${proposal.id}`}>Review change</a></article>; })}</div>{resolved.length > 0 && <details className="completed-group"><summary>Recently decided <ChevronDown aria-hidden="true" size={18} /></summary>{resolved.map((proposal) => <p key={proposal.id}><strong>{findActivity(proposal.occurrenceId).source.title}</strong> · {proposal.status === 'approved' ? 'Approved' : 'Not added'}</p>)}</details>}</div>;
}

function ReviewDetailScreen({ proposal, state, setState }: { proposal: ChangeProposal; state: PrototypeState; setState: (state: PrototypeState) => void }) {
  const activity = findActivity(proposal.occurrenceId); const [notice, setNotice] = useState<Notice>(null);
  function approve() { const previous = state.details[activity.id]; const nextDetail = { occurrenceId: activity.id, ...(proposal.field === 'handoff' ? { handoff: proposal.proposedValue } : { arrival: proposal.proposedValue }), updatedAt: new Date().toISOString() }; const nextProposal = { ...proposal, status: 'approved' as const }; const next = { ...state, details: { ...state.details, [activity.id]: nextDetail }, proposals: { ...state.proposals, [proposal.id]: nextProposal } }; setState(next); setNotice({ message: 'Change approved for this activity. Family calendar unchanged.', undo: () => { const details = { ...next.details }; if (previous) details[activity.id] = previous; else delete details[activity.id]; setState({ ...next, details, proposals: { ...next.proposals, [proposal.id]: proposal } }); setNotice({ message: 'Approval undone.' }); } }); }
  function decline() { setState({ ...state, proposals: { ...state.proposals, [proposal.id]: { ...proposal, status: 'declined' } } }); setNotice({ message: 'Change was not added. Family calendar unchanged.' }); }
  return <div className="narrow-screen"><a className="back-link" href="/review"><ArrowLeft aria-hidden="true" size={18} />Back to review</a><header className="page-heading"><p className="eyebrow">Parent decision</p><h1>Review change</h1><p>{activity.source.title} · {activity.source.time}</p></header><NoticeBar notice={notice} /><section className="comparison-panel"><div><span>Currently in Minder</span><p>{proposal.currentValue || 'No detail yet'}</p></div><div className="proposed-value"><span>Proposed for Minder</span><p>{proposal.proposedValue}</p></div></section><section className="scope-box"><ShieldCheck aria-hidden="true" /><div><strong>This activity only</strong><p>This changes details in Minder. It does not change the family calendar.</p></div></section><section className="detail-panel source-panel"><SourceBadge activity={activity} /><h2>Read-only source facts</h2><SourceFacts activity={activity} /><p>Proposed by {proposal.submittedBy} from {proposal.inputOrigin} text. Audio is not saved.</p></section>{proposal.status === 'pending-review' && <div className="decision-actions"><button className="button button-primary" data-primary-action type="button" onClick={approve}>Approve change</button><button className="button button-secondary" type="button" onClick={decline}>Don’t add this</button><a className="text-link" href="/capture">Ask for clarification</a></div>}</div>;
}

function SummaryScreen() { return <div className="narrow-screen"><header className="page-heading"><p className="eyebrow">Research surface</p><h1>Shape the next iteration</h1><p>Direct use and pilot-led feedback decide what we improve next.</p></header><section className="detail-panel"><h2>Current feedback</h2><p>Packing lists, shared calendar integration, and easier entry are the strongest starting signals.</p><a className="button button-primary" data-primary-action href="/today">Return to the prototype</a></section></div>; }

export function PrototypeExperience({ screen, activityId, proposalId }: Props) {
  const [state, setStateValue] = useState<PrototypeState>(() => readPrototypeState());
  function setState(next: PrototypeState) { setStateValue(next); writePrototypeState(next); }
  useEffect(() => { setStateValue(readPrototypeState()); }, []);
  if (screen === 'activity') return <ActivityScreen activity={findActivity(activityId)} state={state} setState={setState} />;
  if (screen === 'capture') {
    const selected = typeof window === 'undefined' ? undefined : new URLSearchParams(window.location.search).get('activity') ?? undefined;
    return <CaptureScreen activity={findActivity(selected)} state={state} />;
  }
  if (screen === 'capture-review') return <CaptureReviewScreen state={state} setState={setState} />;
  if (screen === 'routines') return <RoutinesScreen state={state} setState={setState} />;
  if (screen === 'plan') return <PlanScreen state={state} />;
  if (screen === 'review-queue') return <ReviewQueueScreen state={state} />;
  if (screen === 'review-detail') return <ReviewDetailScreen proposal={state.proposals[proposalId ?? ''] ?? Object.values(state.proposals)[0]} state={state} setState={setState} />;
  if (screen === 'summary') return <SummaryScreen />;
  return <TodayScreen state={state} setState={setState} />;
}
