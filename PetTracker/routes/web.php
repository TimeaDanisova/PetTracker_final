<?php

use Illuminate\Support\Facades\Route;
use App\Http\Controllers\Admin\AdminAuthController;
use App\Http\Controllers\Admin\AdminDashboardController;
use App\Http\Controllers\DownloadController;



Route::get('/', function () {
    return redirect()->route('admin.dashboard');
});

Route::get('/download/pettracker-android', [DownloadController::class, 'petTrackerAndroid'])->name('download.pettracker.android');


Route::prefix('admin')->name('admin.')->group(function () {
    Route::middleware('guest')->group(function () {
        Route::get('/login', [AdminAuthController::class, 'create'])->name('login');
        Route::post('/login', [AdminAuthController::class, 'store'])->name('login.store');
    });

    Route::middleware(['auth', 'admin'])->group(function () {
        Route::get('/dashboard', [AdminDashboardController::class, 'index'])->name('dashboard');
        Route::post('/devices', [AdminDashboardController::class, 'storeDevice'])->name('devices.store');
        Route::get('/devices/{device}/qr', [AdminDashboardController::class, 'downloadQr'])->name('devices.qr');
        Route::post('/logout', [AdminAuthController::class, 'destroy'])->name('logout');
        Route::get('/devices/{device}/pdf/view', [AdminDashboardController::class, 'viewPdf'])->name('devices.pdf.view');
        Route::get('/devices/{device}/pdf/download', [AdminDashboardController::class, 'downloadPdf'])->name('devices.pdf.download');
    });
});