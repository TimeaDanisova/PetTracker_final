<?php

namespace App\Http\Controllers;

use Illuminate\Http\Request;

class DownloadController extends Controller
{
   public function petTrackerAndroid()
    {
        $path = public_path('download/pettracker-android.apk');

        abort_unless(file_exists($path), 404);

        return response()->download(
            $path,
            'pettracker-android.apk',
            [
                'Content-Type' => 'application/vnd.android.package-archive',
            ]
        );
    }
}
