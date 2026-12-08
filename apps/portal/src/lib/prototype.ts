export type Role = 'caregiver' | 'parent-planner' | 'older-child';
export type ActivityStatus = 'attention' | 'ready' | 'happening' | 'later' | 'done';
export type Freshness = 'fresh' | 'stale' | 'unavailable' | 'unmatched';
export type ProposalStatus = 'pending-review' | 'approved' | 'declined' | 'needs-clarification';

export interface Person { id: 'maya' | 'leo' | 'sam'; name: string; emoji: string; tone: 'a' | 'b' | 'c'; }
export interface SourceEvent { sourceEventId: string; title: string; startsAt: string; endsAt: string; time: string; endTime: string; place: string; calendar: string; freshness: Freshness; recurrence: string; }
export interface PackingItem { id: string; label: string; }
export interface Activity { id: string; slug: string; familyId: 'pilot-family'; dateLabel: string; person: Person; status: ActivityStatus; source: SourceEvent; leaveBy?: string; localDetail?: string; handoff?: string; packing: PackingItem[]; }
export interface FamilyPlanDetail { occurrenceId: string; arrival?: string; handoff?: string; packingItemIds?: string[]; updatedAt: string; }
export interface ActivityVisual { emoji: string; color: string; }
export interface ChangeProposal { id: string; occurrenceId: string; field: 'arrival' | 'handoff' | 'packing'; currentValue?: string; proposedValue: string; inputOrigin: 'typed' | 'dictated' | 'pasted'; submittedBy: string; submittedAt: string; scope: 'this-occurrence'; status: ProposalStatus; }
export interface Routine { id: string; title: string; activityKind: string; nextUse: string; packing: PackingItem[]; handoff?: string; }
export interface PrototypeState { version: 2; details: Record<string, FamilyPlanDetail>; packed: Record<string, boolean>; completed: Record<string, boolean>; proposals: Record<string, ChangeProposal>; visuals: Record<string, ActivityVisual>; }

export const people: Person[] = [
  { id: 'maya', name: 'Maya', emoji: '🌸', tone: 'a' },
  { id: 'leo', name: 'Leo', emoji: '⚡', tone: 'b' },
  { id: 'sam', name: 'Sam', emoji: '🐬', tone: 'c' },
];

export const activities: Activity[] = [
  {
    id: 'pilot-family:event-soccer:2026-08-20T16:30:00-05:00', slug: 'soccer-practice', familyId: 'pilot-family', dateLabel: 'Today', person: people[0], status: 'attention', leaveBy: '4:05 PM',
    source: { sourceEventId: 'event-soccer', title: 'Soccer practice', startsAt: '2026-08-20T16:30:00-05:00', endsAt: '2026-08-20T17:45:00-05:00', time: '4:30 PM', endTime: '5:45 PM', place: 'North Field, 100 Demo Way, Chicago, IL 60600', calendar: 'Synthetic family calendar', freshness: 'fresh', recurrence: 'Weekly · this occurrence' },
    packing: [{ id: 'cleats', label: 'Cleats' }, { id: 'water', label: 'Water bottle' }, { id: 'jersey', label: 'Blue jersey' }], handoff: 'Parent pickup after practice.',
  },
  {
    id: 'pilot-family:event-library:2026-08-20T15:15:00-05:00', slug: 'library-pickup', familyId: 'pilot-family', dateLabel: 'Today', person: people[2], status: 'happening',
    source: { sourceEventId: 'event-library', title: 'Library pickup', startsAt: '2026-08-20T15:15:00-05:00', endsAt: '2026-08-20T15:30:00-05:00', time: '3:15 PM', endTime: '3:30 PM', place: 'Oak Street Library, 200 Sample St, Chicago, IL 60600', calendar: 'Synthetic family calendar', freshness: 'fresh', recurrence: 'One time' },
    localDetail: 'Meet by the children’s desk.', packing: [{ id: 'library-card', label: 'Library card' }],
  },
  {
    id: 'pilot-family:event-piano:2026-08-20T13:00:00-05:00', slug: 'piano-lesson', familyId: 'pilot-family', dateLabel: 'Today', person: people[1], status: 'done',
    source: { sourceEventId: 'event-piano', title: 'Piano lesson', startsAt: '2026-08-20T13:00:00-05:00', endsAt: '2026-08-20T13:45:00-05:00', time: '1:00 PM', endTime: '1:45 PM', place: 'Music Room 2, 300 Example Ave, Chicago, IL 60600', calendar: 'Synthetic family calendar', freshness: 'fresh', recurrence: 'Weekly · this occurrence' },
    localDetail: 'Use the side entrance.', packing: [{ id: 'lesson-book', label: 'Lesson book' }],
  },
  {
    id: 'pilot-family:event-swim:2026-08-20T18:15:00-05:00', slug: 'swim-practice', familyId: 'pilot-family', dateLabel: 'Today', person: people[1], status: 'later', leaveBy: '5:45 PM',
    source: { sourceEventId: 'event-swim', title: 'Swim practice', startsAt: '2026-08-20T18:15:00-05:00', endsAt: '2026-08-20T19:00:00-05:00', time: '6:15 PM', endTime: '7:00 PM', place: 'Community Pool, 400 Example Blvd, Chicago, IL 60600', calendar: 'Synthetic family calendar', freshness: 'fresh', recurrence: 'Weekly · this occurrence' },
    localDetail: 'Use locker room B.', packing: [{ id: 'suit', label: 'Swimsuit' }, { id: 'towel', label: 'Towel' }, { id: 'goggles', label: 'Goggles' }],
  },
];

export const proposalFixtures: ChangeProposal[] = [
  { id: 'arrival-east-entrance', occurrenceId: activities[0].id, field: 'arrival', currentValue: '', proposedValue: 'Use the east entrance. Pickup is beside field 2.', inputOrigin: 'pasted', submittedBy: 'Harper · caregiver', submittedAt: 'Today at 2:42 PM', scope: 'this-occurrence', status: 'pending-review' },
  { id: 'swim-handoff', occurrenceId: activities[3].id, field: 'handoff', currentValue: '', proposedValue: 'Aunt Jordan will meet Sam in the lobby after practice.', inputOrigin: 'typed', submittedBy: 'Harper · caregiver', submittedAt: 'Today at 1:18 PM', scope: 'this-occurrence', status: 'pending-review' },
];

export const routines: Routine[] = [
  { id: 'soccer-ready', title: 'Soccer practice', activityKind: 'Sports', nextUse: 'Today at 4:30 PM', packing: activities[0].packing, handoff: 'Confirm who handles pickup.' },
  { id: 'after-school', title: 'After-school pickup', activityKind: 'Pickup', nextUse: 'Tomorrow at 3:10 PM', packing: [{ id: 'snack', label: 'Snack' }, { id: 'water', label: 'Water bottle' }, { id: 'homework', label: 'Homework folder' }], handoff: 'Text the parent once everyone is in the car.' },
];

export const activityIds = activities.map((activity) => activity.slug);
export const proposalIds = proposalFixtures.map((proposal) => proposal.id);
export const storageKey = 'family-plan-prototype-v2';

export function initialPrototypeState(): PrototypeState {
  return { version: 2, details: {}, packed: {}, completed: {}, proposals: Object.fromEntries(proposalFixtures.map((proposal) => [proposal.id, proposal])), visuals: {} };
}

export function readPrototypeState(): PrototypeState {
  if (typeof window === 'undefined') return initialPrototypeState();
  try {
    const raw = window.localStorage.getItem(storageKey);
    if (!raw) return initialPrototypeState();
    const parsed = JSON.parse(raw) as Partial<PrototypeState>;
    if (parsed.version !== 2) return initialPrototypeState();
    return { version: 2, details: parsed.details ?? {}, packed: parsed.packed ?? {}, completed: parsed.completed ?? {}, proposals: { ...Object.fromEntries(proposalFixtures.map((proposal) => [proposal.id, proposal])), ...(parsed.proposals ?? {}) }, visuals: parsed.visuals ?? {} };
  } catch { return initialPrototypeState(); }
}

export function writePrototypeState(state: PrototypeState) { window.localStorage.setItem(storageKey, JSON.stringify(state)); }
export function findActivity(id?: string) { return activities.find((activity) => activity.id === id || activity.slug === id) ?? activities[0]; }
