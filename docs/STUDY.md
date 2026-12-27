# Study

Lumen's study companion: your `~/Academics` folder, past papers, VTOP's lecture plans and
syllabi, and your progress — in the AmazeCC app's **Study** section (Ctrl+Super+A), the
launcher and Halo. It needs AmazeCC set up (Settings → AmazeCC); `scripts/study.py` does
the work and `shell/services/Study.qml` runs it in the background.

## Where things come from

| What | Source | Saved to |
|---|---|---|
| Past papers (PYQs) | five collections: **MIC PYQs** (`pyq.microsoftinnovationsclub.in`, which carries vhelp's papers), **AmazeCC's question bank** (approved uploads), **ExamCooker** (ACM-VIT, its public course pages), and the GitHub repos **Nirant07/VIT-Papers** and **puneet-chandna/VIT-PYQPs-Paaji** — matched to your courses by code, title or the short name a collection uses (DBMS, TOC, OS, Java); the same paper from two collections (identical file) is kept once, and nothing you already have in your own folders is fetched again | `<course>/Exams & Question Papers/PYQs/CAT 1 2025 Slot B2.pdf` |
| Lecture plans | VTOP's course page for *your* slot and teacher, through your AmazeCC API | `~/.local/state/lumen/study/lectures.json` |
| Teachers' files | the same course page; you choose what to save | `<course>/<notes folder>/From your teacher/<date> <topic>.pptx` |
| Syllabi | VTOP's curriculum page (a course with theory and lab gets both) | `<course>/Syllabus/<code> Syllabus ETH (VTOP).pdf` |
| Missed classes | AmazeCC's daily attendance history (a class where the total went up but you didn't) | — |
| Events, buses | your AmazeCC API's public pages | — |
| Search index | your notes and PDFs; scanned question papers are read with OCR (tesseract) | `~/.cache/lumen/study/` |
| Progress | papers done, modules revised, flashcard reviews, study sessions | `~/.local/state/lumen/study/progress.json` |

The collections are checked at most once every 20 hours, only for your courses, one
request a second, at most 120 downloads a run (the rest come the next day); a paper you
delete isn't fetched again. Postgraduate (MCA) versions of a course are skipped. vhelp
itself (`vhelpcc.com/pyqs`) is a page drawn by JavaScript with no links to read; its papers
arrive through the MIC collection.
Course folders are found by the code at the start of the folder's name
(`BACSE202 - Database Systems (DBMS)`), else by its title, in the semester folder marked
`(Current)`. Unity projects (folders with `Assets` and `ProjectSettings`) are never indexed.

## In the background

- **Daily:** new past papers → a Halo card ("3 new past papers · Database Systems").
- **Every 3 days:** lecture plans and syllabi from VTOP; new files from a teacher → a Halo card.
  VTOP only opens a class by slot and teacher, so finding yours the first time takes a few
  minutes; it's remembered. A class VTOP doesn't list yet is looked for again once a week, when
  your timetable changes, or with **Update from VTOP**.
- **Every 6 hours:** the search index (only what changed).
- **Before an exam (6 days out):** once a day, "FAT in 4 days — 8 past FAT papers, 2 done",
  with Past papers and Revise 45 min.
- **Mornings (first unlock, 6–12):** exams this week, a paper to practise, labs today.
- **Downloads:** a course file lands in `~/Downloads` → "File into Database Systems?
  → Assignments & Labs" (it uses the subfolders each course really has).
- **Backup:** if the 23:00 vault backup didn't run or logged an error, Halo says so.

## The app's Study pages

**Study** (upcoming exams with seat and papers done; each course: papers, lectures covered,
minutes studied this week, attendance and how many classes you can still miss, what you need
in the FAT for S/A/B/C on VIT's absolute scale; missed classes and their topics; recent files;
the backup; making the next semester's folders) · **Past papers** (search; filter by subject,
exam, year, collection, practised or not, with an answer key; sort; every subject is listed
with its count; tick what you've practised; **Add papers** or drop files on the page — copied
into `Exams & Question Papers/Added`, never moved; **What comes up**, see below;
ask Halo about a paper) · **Lectures** (search topics; all / covered / coming / missed /
theory / lab; your teacher's files, saved one by one or all; syllabus PDFs; a module checklist) · **Flashcards** (from `**Term:** meaning`
lines and headed sections in your cheat sheets, plus `flashcards.json`; a file with `<!-- no flashcards -->` in it is skipped; **Add a card**;
Again / Hard / Good / Easy) · **Find notes** (by subject, file type, and name vs contents)
· **Events & buses** (search, kind, this week / month, free).

## Attendance for the rest of the semester

From your timetable and VTOP's academic calendar (holidays, Saturdays that follow another
day), the Attendance page says for each course when you're back at the minimum if you attend
everything, and how many of the classes left you can miss and still end at it. A lab counts
twice in VTOP and is missed as a whole. Class reminders say so when you can't miss one.

## What comes up

For a chosen subject, Past papers shows its topics by how often the papers ask them. The
topics come from your teacher's lecture plan, else from the syllabus PDF, and the count is a
text match, so treat it as a hint.

A course can carry a better table: a `topics.json` in one of its folders (next to the
revision notes). Then the page shows that, with marks, what is asked and book pages, follows
the exam filter, and opens the PDFs lying next to it.

```json
{"papers": {"FAT": 11, "CAT-1": 17, "CAT-2": 15},
 "topics": [{"topic": "CRC", "module": 2, "fat": 6, "cat1": 5, "cat2": 0,
             "marks": "5–10", "asks": "Divide, send, check", "book": "Peterson 2.4.3"}],
 "new": [{"topic": "SCTP"}]}
```

`new` lists syllabus topics no paper has asked yet. A course that joins two older ones can give a
topic its own total, `"of": {"FAT": 8, "CAT-1": 7, "CAT-2": 6}`: the papers that could have asked it.

## Mock test

Study → Mock test (or "mock test for cn"): CAT 1 and CAT 2 are 50 marks in 90 minutes from modules 1–2
and 3–4, the FAT is 100 marks in 3 hours from all of them. You write on paper; at the end the answers
appear, you give yourself marks, and topics under 60 % are listed to practise again. The next test
prefers questions you haven't had lately and topics the real exams ask often. A running test goes on
if you close the app.

The questions come from a `mock.json` next to the course's revision notes:

```json
{"questions": [{"id": "crc1", "module": 2, "topic": "CRC", "source": "FAT Apr/May 2026", "marks": 10,
                "q": "Markdown", "a": "Markdown"}]}
```

A course without one gets one of its past papers instead, with the clock but no answers.

## Ask your notes

"What is a deadlock from my notes", "what do my books say about B+ trees", `/notes …`, or the My notes
chip in Halo. Lumen finds the pages that answer it best in your notes, slides, books and papers, Halo
answers from those, and each fact has the number of the page: press it to open the PDF there (in
Okular). Name a course ("… in os") to look there first. With no model set up you get the pages
themselves.

The search happens on this computer. Those few pages then go to the model you chose in Halo; with a
model on this computer, nothing leaves it. Scanned books without text can't be searched (scanned
question papers can: they are read with OCR). The index is `~/.cache/lumen/study/pages.db`.

## Launcher and Halo

- Launcher: `s deadlock` (your notes), `pyq dbms` (that course's papers), `revise os 30`,
  and the entries Study, Past papers, Lecture plan, Flashcards, Find in my notes.
- Halo: "past papers for dbms", "what did I miss in OS", "study moc for 30 minutes",
  "what comes up in the dbms fat", "find deadlock in my notes", "quiz me on java", "mock test for cn",
  "what is a deadlock from my notes".
  (Course names: code, title, initials, or the abbreviation in your folder name.)

## Not available

- The class average (`marks/stats`) needs AmazeCC's class sharing; the teacher search returns
  nothing. Teachers' files need a newer AmazeCC, see below.
- AR/VR and Soft Skills have no papers in any of the collections yet (checked daily); Java's
  come from the GitHub collections.
- AR/VR's and Models of Computation's teachers haven't published lecture plans on VTOP.

## A newer AmazeCC beside your own

If there is a checkout of a newer AmazeCC API (with its packages installed) in
`~/.local/share/lumen/amazecc-api`, Lumen asks it for attendance, course pages and teachers'
files, and your own API for everything else. An older API can come back without slots or
attendance when VTOP changes its pages; the newest one no longer has every route (exams, class
messages, fees, proctor). Together they cover all of it.

It listens on `127.0.0.1:3001` only while it's used: `scripts/amazecc-newer.sh` stops it after
10 quiet minutes. If it can't start, your own API answers as before. Remove the folder to go
back to one API.
