/*
 * nautilus-menu-icons.c: add icons to GTK popover menu items
 *
 * Copyright (C) 2026  HateByFate
 *
 * This program is free software; you can redistribute it and/or
 * modify it under the terms of the GNU General Public License as
 * published by the Free Software Foundation; either version 2 of the
 * License, or (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
 * General Public License for more details.
 *
 * You should have received a copy of the GNU General Public
 * License along with this program; if not, see <http://www.gnu.org/licenses/>.
 *
 * GTK 4 hardcodes "no icon when the menu item has a text"
 * (gtkmodelbutton.c: gtk_widget_set_visible (self->image,
 * has_icon && (self->iconic || !has_text))), and the icon attribute of
 * GMenu only selects the icon, it cannot force it visible.
 *
 * Rather than rebuilding the menu items (and losing keyboard navigation,
 * submenus, action state and accessibility that GTK implements), we
 * insert a plain GtkImage into the internal, private GtkModelButton that
 * GTK itself created for the item.  GtkModelButton lays its children out
 * with a box layout, so an extra child is measured and drawn normally.
 */

#include "nautilus-menu-icons.h"

#define ICON_PIXEL_SIZE 16
#define ICON_SPACING 8

typedef struct
{
    const char *key;
    const char *icon;
} IconEntry;

/* Keys are either GMenu item "action" names or Nautilus-specific
 * "nautilus-menu-item" ids (for items that have a submenu and no action). */
static const IconEntry icon_entries[] = {
    /* Background menu */
    { "view.new-folder", "folder-new-symbolic" },
    { "templates-submenu", "document-new-symbolic" },
    { "view.open-current-directory-with-other-application", "document-open-symbolic" },
    { "view.current-directory-console", "utilities-terminal-symbolic" },
    { "view.paste", "edit-paste-symbolic" },
    { "view.create-link", "emblem-symbolic-link" },
    { "view.select-all", "edit-select-all-symbolic" },
    { "view.empty-trash", "user-trash-full-symbolic" },
    { "view.current-directory-properties", "document-properties-symbolic" },

    /* Selection menu */
    { "view.extract-here", "package-x-generic-symbolic" },
    { "view.extract-to", "package-x-generic-symbolic" },
    { "view.open-with-other-application", "document-open-symbolic" },
    { "view.run-in-terminal", "system-run-symbolic" },
    { "open_in_view_submenu", "document-open-symbolic" },
    { "view.open-with-default-application", "document-open-symbolic" },
    { "view.open-item-new-tab", "tab-new-symbolic" },
    { "view.open-item-new-window", "window-new" },
    { "view.console", "utilities-terminal-symbolic" },
    { "view.open-item-location", "folder-open-symbolic" },
    { "scripts-submenu", "text-x-script" },
    { "view.open-scripts-folder", "folder-open-symbolic" },

    /* Drives */
    { "view.mount-volume", "drive-harddisk-symbolic" },
    { "view.unmount-volume", "media-eject-symbolic" },
    { "view.eject-volume", "media-eject-symbolic" },
    { "view.start-volume", "drive-removable-media-symbolic" },
    { "view.stop-volume", "drive-removable-media-symbolic" },
    { "view.detect-media", "media-removable-symbolic" },

    /* Move / copy */
    { "view.cut", "edit-cut-symbolic" },
    { "view.copy", "edit-copy-symbolic" },
    { "view.move-to", "folder-move" },
    { "view.copy-to", "folder-copy" },

    /* File actions */
    { "view.rename", "document-edit-symbolic" },
    { "view.paste-into", "edit-paste-symbolic" },
    { "view.create-link-in-place", "emblem-symbolic-link" },
    { "view.compress", "package-x-generic-symbolic" },
    { "view.set-as-wallpaper", "image-x-generic-symbolic" },
    { "view.move-to-trash", "user-trash-symbolic" },
    { "view.delete-from-trash", "edit-delete-symbolic" },
    { "view.delete-permanently-menu-item", "edit-delete-symbolic" },
    { "view.permanent-delete-permanently-menu-item", "edit-delete-symbolic" },
    { "view.restore-from-trash", "edit-undo-symbolic" },
    { "view.remove-from-recent", "list-remove-symbolic" },
    { "view.unstar", "non-starred-symbolic" },

    /* Network view */
    { "view.copy-network-address", "edit-copy-symbolic" },
    { "view.remove-recent-server", "list-remove-symbolic" },

    /* Properties */
    { "view.properties", "document-properties-symbolic" },
};

static char *
label_without_mnemonics (const char *label)
{
    GString *stripped = g_string_sized_new (strlen (label));

    for (const char *p = label; *p != '\0'; p++)
    {
        if (*p != '_')
        {
            g_string_append_c (stripped, *p);
        }
    }

    return g_string_free (stripped, FALSE);
}

static const char *
lookup_icon (const char *key)
{
    if (key == NULL)
    {
        return NULL;
    }

    for (gsize i = 0; i < G_N_ELEMENTS (icon_entries); i++)
    {
        if (g_strcmp0 (icon_entries[i].key, key) == 0)
        {
            return icon_entries[i].icon;
        }
    }

    return NULL;
}

/* Walk a GMenuModel (sections and submenus included) and remember which icon
 * belongs to which action name and label. */
/* Icons for items that have no action and no known id, chosen by the parent
 * submenu (template files, user scripts). */
static const char *
default_icon_for_submenu (const char *id)
{
    if (g_strcmp0 (id, "scripts-submenu") == 0)
    {
        return "text-x-script";
    }

    if (g_strcmp0 (id, "templates-submenu") == 0)
    {
        return "text-x-generic";
    }

    return NULL;
}

static void
collect_icons (GMenuModel *model,
               GHashTable *by_action,
               GHashTable *by_label,
               const char *default_icon)
{
    int n_items = g_menu_model_get_n_items (model);

    for (int i = 0; i < n_items; i++)
    {
        g_autoptr (GMenuItem) item = g_menu_item_new_from_model (model, i);
        g_autofree char *action = NULL;
        g_autofree char *id = NULL;
        g_autofree char *label = NULL;
        g_autoptr (GMenuModel) section = NULL;
        g_autoptr (GMenuModel) submenu = NULL;
        const char *icon;

        g_menu_item_get_attribute (item, G_MENU_ATTRIBUTE_ACTION, "s", &action);
        g_menu_item_get_attribute (item, "nautilus-menu-item", "s", &id);
        g_menu_item_get_attribute (item, G_MENU_ATTRIBUTE_LABEL, "s", &label);

        icon = lookup_icon (action);
        if (icon == NULL)
        {
            icon = lookup_icon (id);
        }

        if (icon == NULL)
        {
            icon = default_icon;
        }

        if (icon != NULL)
        {
            if (action != NULL)
            {
                g_hash_table_insert (by_action, g_strdup (action), g_strdup (icon));
            }

            if (label != NULL)
            {
                g_hash_table_insert (by_label, g_strdup (label), g_strdup (icon));
                g_hash_table_insert (by_label, label_without_mnemonics (label),
                                     g_strdup (icon));
            }
        }

        section = g_menu_model_get_item_link (model, i, G_MENU_LINK_SECTION);
        if (section != NULL)
        {
            collect_icons (section, by_action, by_label, default_icon);
        }

        submenu = g_menu_model_get_item_link (model, i, G_MENU_LINK_SUBMENU);
        if (submenu != NULL)
        {
            const char *submenu_icon = default_icon_for_submenu (id);

            collect_icons (submenu, by_action, by_label,
                           submenu_icon != NULL ? submenu_icon : default_icon);
        }
    }
}

static const char *
icon_for_label (GHashTable *by_label,
                const char *text)
{
    const char *icon;
    g_autofree char *stripped = NULL;

    icon = g_hash_table_lookup (by_label, text);
    if (icon != NULL)
    {
        return icon;
    }

    /* GtkModelButton strips the mnemonic from its text. */
    stripped = label_without_mnemonics (text);
    return g_hash_table_lookup (by_label, stripped);
}

static GtkWidget *
find_label (GtkWidget *widget)
{
    for (GtkWidget *child = gtk_widget_get_first_child (widget);
         child != NULL;
         child = gtk_widget_get_next_sibling (child))
    {
        if (GTK_IS_LABEL (child))
        {
            return child;
        }
    }

    return NULL;
}

/* GtkModelButton unparents only its own children in finalize, so we have to
 * take care of the image we inserted ourselves. */
static void
on_model_button_destroy (GtkWidget *button,
                         GtkWidget *image)
{
    gtk_widget_unparent (image);
}

static void
maybe_add_icon (GtkWidget  *widget,
                GHashTable *by_action,
                GHashTable *by_label)
{
    const char *icon = NULL;
    const char *action = NULL;
    GtkWidget *label;
    GtkWidget *image;
    GtkIconTheme *icon_theme;

    /* GtkModelButton is private to GTK; identify it by type name. */
    if (!g_str_equal (G_OBJECT_TYPE_NAME (widget), "GtkModelButton"))
    {
        return;
    }

    if (g_object_get_data (G_OBJECT (widget), "-nautilus-menu-icon") != NULL)
    {
        return;
    }

    if (GTK_IS_ACTIONABLE (widget))
    {
        action = gtk_actionable_get_action_name (GTK_ACTIONABLE (widget));
    }

    if (action != NULL)
    {
        icon = g_hash_table_lookup (by_action, action);
    }

    if (icon == NULL)
    {
        g_autofree char *text = NULL;

        if (g_object_class_find_property (G_OBJECT_GET_CLASS (widget), "text") != NULL)
        {
            g_object_get (widget, "text", &text, NULL);
        }

        if (text != NULL)
        {
            icon = icon_for_label (by_label, text);
        }
    }

    if (icon == NULL)
    {
        return;
    }

    icon_theme = gtk_icon_theme_get_for_display (gtk_widget_get_display (widget));
    if (!gtk_icon_theme_has_icon (icon_theme, icon))
    {
        return;
    }

    label = find_label (widget);
    if (label == NULL)
    {
        return;
    }

    image = gtk_image_new_from_icon_name (icon);
    gtk_image_set_pixel_size (GTK_IMAGE (image), ICON_PIXEL_SIZE);
    gtk_widget_set_valign (image, GTK_ALIGN_CENTER);

    if (gtk_widget_get_direction (widget) == GTK_TEXT_DIR_RTL)
    {
        gtk_widget_set_margin_start (image, ICON_SPACING);
    }
    else
    {
        gtk_widget_set_margin_end (image, ICON_SPACING);
    }

    gtk_widget_insert_before (image, widget, label);
    g_signal_connect (widget, "destroy",
                      G_CALLBACK (on_model_button_destroy), image);
    g_object_set_data (G_OBJECT (widget), "-nautilus-menu-icon", image);
}

static void
apply_icons_to_popover (GtkPopoverMenu *popover,
                        GHashTable     *by_action,
                        GHashTable     *by_label);

static void
apply_icons (GtkWidget  *container,
             GHashTable *by_action,
             GHashTable *by_label)
{
    for (GtkWidget *child = gtk_widget_get_first_child (container);
         child != NULL;
         child = gtk_widget_get_next_sibling (child))
    {
        if (GTK_IS_POPOVER_MENU (child))
        {
            /* A submenu popover is a widget child of its GtkModelButton. */
            apply_icons_to_popover (GTK_POPOVER_MENU (child), by_action, by_label);
        }

        maybe_add_icon (child, by_action, by_label);
        apply_icons (child, by_action, by_label);
    }
}

static void
apply_icons_to_popover (GtkPopoverMenu *popover,
                        GHashTable     *by_action,
                        GHashTable     *by_label)
{
    GtkWidget *content = gtk_popover_get_child (GTK_POPOVER (popover));

    if (content == NULL)
    {
        return;
    }

    apply_icons (content, by_action, by_label);
}

static void
update_popover (GtkPopoverMenu *popover)
{
    g_autoptr (GHashTable) by_action = NULL;
    g_autoptr (GHashTable) by_label = NULL;
    GMenuModel *model;

    by_action = g_hash_table_new_full (g_str_hash, g_str_equal, g_free, g_free);
    by_label = g_hash_table_new_full (g_str_hash, g_str_equal, g_free, g_free);

    model = gtk_popover_menu_get_menu_model (popover);
    if (model == NULL)
    {
        return;
    }

    collect_icons (model, by_action, by_label, NULL);
    apply_icons_to_popover (popover, by_action, by_label);
}

static void
on_popover_map (GtkWidget *widget,
                gpointer   user_data)
{
    update_popover (GTK_POPOVER_MENU (widget));
}

static void
on_menu_model_changed (GObject    *object,
                       GParamSpec *pspec,
                       gpointer    user_data)
{
    update_popover (GTK_POPOVER_MENU (object));
}

void
nautilus_menu_icons_install (GtkPopoverMenu *popover)
{
    g_return_if_fail (GTK_IS_POPOVER_MENU (popover));

    if (g_object_get_data (G_OBJECT (popover), "-nautilus-menu-icons") != NULL)
    {
        return;
    }

    g_object_set_data (G_OBJECT (popover), "-nautilus-menu-icons", GINT_TO_POINTER (1));

    g_signal_connect (popover, "map", G_CALLBACK (on_popover_map), NULL);
    g_signal_connect (popover, "notify::menu-model",
                      G_CALLBACK (on_menu_model_changed), NULL);

    /* Menus that are already built (created once from a .ui file) get their
     * icons right away; for menus created on demand this is a no-op. */
    update_popover (popover);
}
