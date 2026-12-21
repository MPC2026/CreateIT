<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\BelongsToMany;

class Project extends Model
{
    use HasFactory;

    protected $fillable = [
        'owner_id',
        'title',
        'logline',
        'plot',
        'structure',
        'medium',
        'runtime',
        'genres',
        'payload',
    ];

    protected $casts = [
        'genres' => 'array',
        'payload' => 'array',
    ];

    public function owner(): BelongsTo
    {
        return $this->belongsTo(User::class, 'owner_id');
    }

    public function collaborators(): BelongsToMany
    {
        return $this->collaboratedBy();
    }

    public function collaboratedBy()
    {
        return $this->belongsToMany(User::class, 'project_user')
            ->withPivot(['role', 'status', 'invited_at', 'accepted_at'])
            ->withTimestamps();
    }

    public function notes()
    {
        return $this->hasMany(ProjectNote::class);
    }

    /// Users who can see this project: owner + accepted collaborators.
    public function scopeVisibleTo($query, User $user)
    {
        return $query->where(function ($q) use ($user) {
            $q->where('owner_id', $user->id)
              ->orWhereHas('collaboratedBy', function ($q2) use ($user) {
                  $q2->where('users.id', $user->id)
                     ->where('project_user.status', 'accepted');
              });
        });
    }
}