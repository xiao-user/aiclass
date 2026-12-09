import { describe, expect, it } from 'vitest';
import { projectV2SnapshotToLesson } from '../src/main/realtime/v2-adapter';

describe('V2ClassroomAdapter snapshot projection', () => {
  it('projects a multi-room v2 snapshot into a complete BoardView LessonView', () => {
    const lesson = projectV2SnapshotToLesson(
      {
        room: {
          id: 'rm_123',
          title: '勾股定理实测',
          joinCode: '482916',
          status: 'live',
          focusMode: 'answering',
          focusMessage: null,
          timerEndsAt: 1_700_000_000_000,
          timerLabel: '随堂测练',
          screenMode: 'trtc',
          seq: 7,
          startedAt: 1_699_999_000_000,
        },
        students: [
          {
            userId: 'usr_1',
            seat: '1',
            displayName: '小明',
            online: true,
            joined: true,
            hand: true,
            stuck: false,
            presence: 'active',
            submittedOpen: 1,
            openCount: 1,
          },
        ],
        pending: [],
        items: [
          {
            id: 'itm_1',
            setId: null,
            exerciseTitle: '随堂测练',
            module: 'quiz',
            kind: 'choice',
            stem: '3² + 4² = ?',
            options: [{ key: 'a', text: '25' }],
            figureUrls: ['https://cdn.example.com/a.png'],
            status: 'revealed',
            allowChange: true,
            openedAt: 1_699_999_500_000,
            timerEndsAt: null,
            submittedCount: 1,
            correctCount: 1,
            wrongCount: 0,
            distribution: [{ label: 'A', count: 1, correct: true }],
          },
        ],
        counts: { roster: 1, joined: 1, online: 1, hands: 1, stuck: 0, pending: 0 },
      },
      'https://134.175.143.14',
    );

    expect(lesson.lessonId).toBe('rm_123');
    expect(lesson.ended).toBe(false);
    expect(lesson.joinLink).toBe('https://134.175.143.14/v2/join?code=482916');
    expect(lesson.projecting).toBe(true);
    expect(lesson.focus.mode).toBe('answering');
    expect(lesson.students[0]?.name).toBe('小明');
    expect(lesson.students[0]?.hand).toBe(true);
    expect(lesson.items[0]?.result).toEqual({ right: 1, wrong: 0, ungraded: 0 });
  });
});
