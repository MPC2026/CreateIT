<?php

use App\Http\Controllers\Api\AuthController;
use App\Http\Controllers\Api\EmailVerificationController;
use App\Http\Controllers\Api\ProjectController;
use App\Http\Controllers\Api\CollaborationController;
use App\Http\Controllers\Api\ProjectNoteController;
use Illuminate\Support\Facades\Route;

/*
|--------------------------------------------------------------------------
| CreateIT API Routes
|--------------------------------------------------------------------------
|
| All routes are prefixed with /api automatically (see bootstrap/app.php).
|
| Public:
|   GET  /api/status                  — health check
|   POST /api/auth/register           — create account
|   POST /api/auth/login              — get token
|
| Authenticated (Bearer token via Sanctum):
|   POST /api/auth/logout
|   GET  /api/auth/me
|   GET  /api/projects                — list user's projects (+ shared)
|   POST /api/projects                — create
|   GET  /api/projects/{project}      — show (full payload)
|   PUT  /api/projects/{project}      — update
|   DELETE /api/projects/{project}    — delete
|   GET  /api/projects/{project}/collaborators
|   POST /api/projects/{project}/collaborators   — invite by email
|   DELETE /api/projects/{project}/collaborators/{user}
|   POST /api/projects/{project}/collaborators/{user}/accept
|   POST /api/projects/{project}/collaborators/{user}/decline
|
*/

Route::get('/status', [AuthController::class, 'status']);

// Public auth routes
Route::post('/auth/register', [AuthController::class, 'register']);
Route::post('/auth/register/confirm', [AuthController::class, 'confirmRegistration']);
Route::post('/auth/register/resend', [AuthController::class, 'resendCode']);
Route::post('/auth/login', [AuthController::class, 'login']);

// Email verification (the link in the email hits verify; no auth needed)
Route::get('/email/verify/{id}/{hash}', [EmailVerificationController::class, 'verify'])
    ->name('verification.verify');
Route::post('/email/verify/{id}/resend', [EmailVerificationController::class, 'resend'])
    ->name('verification.resend');

// Authenticated routes
Route::middleware('auth:sanctum')->group(function () {
    Route::post('/auth/logout', [AuthController::class, 'logout']);
    Route::get('/auth/me', [AuthController::class, 'me']);
    Route::put('/auth/me', [AuthController::class, 'updateProfile']);

    // Email verification (authenticated resend)
    Route::post('/email/verification-notification', [EmailVerificationController::class, 'send'])
        ->name('verification.send');

    // Projects
    Route::get('/projects', [ProjectController::class, 'index']);
    Route::post('/projects', [ProjectController::class, 'store']);
    Route::get('/projects/{project}', [ProjectController::class, 'show']);
    Route::put('/projects/{project}', [ProjectController::class, 'update']);
    Route::delete('/projects/{project}', [ProjectController::class, 'destroy']);

    // Collaborations
    Route::get('/invitations', [CollaborationController::class, 'invitations']);
    Route::get('/projects/{project}/collaborators', [CollaborationController::class, 'index']);
    Route::post('/projects/{project}/collaborators', [CollaborationController::class, 'invite']);
    Route::delete('/projects/{project}/collaborators/{user}', [CollaborationController::class, 'remove']);
    Route::post('/projects/{project}/collaborators/{user}/accept', [CollaborationController::class, 'accept']);
    Route::post('/projects/{project}/collaborators/{user}/decline', [CollaborationController::class, 'decline']);

    // Notes (server-truth, Collaboration v3)
    Route::get('/projects/{project}/notes', [ProjectNoteController::class, 'index']);
    Route::post('/projects/{project}/notes', [ProjectNoteController::class, 'store']);
    Route::post('/notes/{note}/resolve', [ProjectNoteController::class, 'resolve']);
    Route::delete('/notes/{note}', [ProjectNoteController::class, 'destroy']);
});