<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Server-truth notes (Collaboration v3).
     *
     * Notes live ONLY in MySQL — never in the project payload, never in
     * app UserDefaults. The app refetches them on open/Refresh; the badge
     * is derived from unresolved notes not written by the current user.
     */
    public function up(): void
    {
        Schema::create('project_notes', function (Blueprint $table) {
            $table->id();
            $table->foreignId('project_id')->constrained()->cascadeOnDelete();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->string('element_key')->nullable()->index(); // beat key, scene id, "plot", etc.
            $table->text('body');
            $table->timestamp('resolved_at')->nullable();
            $table->foreignId('resolved_by')->nullable()->constrained('users')->nullOnDelete();
            $table->timestamps();

            $table->index(['project_id', 'resolved_at']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('project_notes');
    }
};