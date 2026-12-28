package com.gymtracker

import androidx.core.content.FileProvider

/** Own class, so it never clashes with a provider of a plugin. */
class UpdateFileProvider : FileProvider(R.xml.update_paths)
