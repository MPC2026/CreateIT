<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Project;
use App\Models\ProjectNote;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Server-truth notes (Collaboration v3).
 *
 * MySQL is the single source of truth. The app refetches notes on open /
 * Refresh — no local copies, no merging, no hashing. The "Notes" badge on
 * an element is derived: unresolved notes whose author is NOT the current
 * user.
 */
class ProjectNoteController extends Controller
{
    /// GET /api/projects/{project}/notes
    /// Returns all notes for the project (any collaborator may read).
    public function index(Request $request, Project $project): JsonResponse
    {
        $this->authorizeProject($request->user(), $project);

        $notes = $project->notes()
            ->with('author:id,name,email')
            ->latest('created_at')
            ->get()
            ->map(fn (ProjectNote $note) => $this->present($note, $request->user()));

        return response()->json([
            'notes' => $notes,
            'unread_count' => $notes->where('is_unread_for_me', true)->count(),
        ]);
    }

    /// POST /api/projects/{project}/notes
    /// Any collaborator (owner or accepted) may add a note.
    public function store(Request $request, Project $project): JsonResponse
    {
        $this->authorizeProject($request->user(), $project);

        $validated = $request->validate([
            'element_key' => 'nullable|string|max:255',
            'body' => 'required|string|max:5000',
        ]);

        $note = $project->notes()->create([
            'user_id' => $request->user()->id,
            'element_key' => $validated['element_key'] ?? null,
            'body' => $validated['body'],
        ]);

        return response()->json([
            'note' => $this->present($note->load('author:id,name,email'), $request->user()),
        ], 201);
    }

    /// POST /api/notes/{note}/resolve
    /// Author or any collaborator on the project may resolve.
    public function resolve(Request $request, ProjectNote $note): JsonResponse
    {
        $project = $note->project;
        $this->authorizeProject($request->user(), $project);

        if (! $note->resolved_at) {
            $note->update([
                'resolved_at' => now(),
                'resolved_by' => $request->user()->id,
            ]);
        }

        return response()->json([
            'note' => $this->present($note->load('author:id,name,email'), $request->user()),
        ]);
    }

    /// DELETE /api/notes/{note}
    /// Only the author may delete their own note.
    public function destroy(Request $request, ProjectNote $note): JsonResponse
    {
        if ($note->user_id !== $request->user()->id) {
            return response()->json(['message' => 'You can only delete your own notes.'], 403);
        }

        $note->delete();

        return response()->json(['message' => 'Deleted.']);
    }

    private function present(ProjectNote $note, $user): array
    {
        return [
            'id' => $note->id,
            'project_id' => $note->project_id,
            'element_key' => $note->element_key,
            'body' => $note->body,
            'author_id' => $note->user_id,
            'author_name' => $note->author?->name ?? $note->author?->email,
            'resolved' => $note->resolved_at !== null,
            'resolved_at' => $note->resolved_at?->toIso8601String(),
            'is_unread_for_me' => $note->resolved_at === null && $note->user_id !== $user->id,
            'created_at' => $note->created_at?->toIso8601String(),
        ];
    }

    private function authorizeProject($user, Project $project): void
    {
        if ($project->owner_id === $user->id) {
            return;
        }

        $pivot = $project->collaboratedBy()
            ->where('users.id', $user->id)
            ->first()?->pivot;

        if (! $pivot || $pivot->status !== 'accepted') {
            abort(403, 'Not a collaborator on this project.');
        }
    }
}